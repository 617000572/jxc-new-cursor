// Package main 提供通用进销存最小可运行 HTTP 服务。
// 职责：
// - 健康检查与库存查询只读接口
// - SO/SD/WT/DN/RMA 最小创建/生成接口（用于联调验证）
// - /v1/postings 过账端点（对 DN 执行库存扣减与分录记录，事务边界内）
// - 幂等等：通过 Idempotency-Key 做简单去重（http_idem），重复提交返回 409
// 依赖：
// - 环境变量 DB_HOST/DB_PORT/DB_USER/DB_PASS/DB_NAME/HTTP_ADDR
// - 数据库迁移已执行（docs/DB/迁移）
// 安全性：demo 级样例，未实现鉴权/鉴别，请勿用于生产。
package main

import (
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"

	_ "github.com/go-sql-driver/mysql"
	"github.com/golang-jwt/jwt/v4"
	"github.com/joho/godotenv"
)

// invRow 表示库存查询返回的一行结果。
type invRow struct {
	WarehouseID int64   `json:"warehouse_id"`
	BinID       int64   `json:"bin_id"`
	SkuID       int64   `json:"sku_id"`
	SkuCode     *string `json:"sku_code"`
	SkuName     *string `json:"sku_name"`
	Brand       *string `json:"brand"`
	Category    *string `json:"category"`
	UomCode     *string `json:"uom_code"`
	BatchID     *string `json:"batch_id"`
	LPN         *string `json:"lpn"`
	Quality     string  `json:"quality_status"`
	QtyPhysical float64 `json:"qty_physical"`
	QtyReserved float64 `json:"qty_reserved"`
	QtyAvail    float64 `json:"qty_available"`
}

// server 封装数据库连接与路由处理方法。
type server struct{ db *sql.DB }

// 最小 JWT 密钥（可通过环境变量 JWT_SECRET 覆盖）
var jwtSecret = []byte(getenv("JWT_SECRET", "change_me"))

// 是否使用存储过程进行库存操作（默认 false）。
// 建议：开发/CI 置为 false（走 Go 事务实现，更易调试与跨平台一致）；
//
//	生产可按需开启 true（部分极端并发场景下延迟略优）。
var useSP = strings.ToLower(getenv("USE_SP", "false")) == "true"

// soCreateReq/SO 行请求体模型（简化）。
type soCreateReq struct {
	Currency     string         `json:"currency"`
	Counterparty string         `json:"counterparty"`
	Lines        []soCreateLine `json:"lines"`
}

type soCreateLine struct {
	SkuID string  `json:"sku_id"`
	Qty   float64 `json:"qty"`
	Price float64 `json:"price"`
	UomID string  `json:"uom_id"`
}

// sdGenReq 从 SO 生成 SD 的请求。
type sdGenReq struct {
	SoID     string         `json:"so_id"`
	Strategy map[string]any `json:"strategy"`
}

// wtCreateReq 根据 SD 生成 WT 的请求（示例中复用 so_id）。
type wtCreateReq struct {
	SdID string `json:"sd_id"`
}

// dnCreateReq 由复核扫码生成 DN 的请求。
type dnCreateReq struct {
	SdID  string        `json:"sd_id"`
	Scans []dnScanInput `json:"scans"`
}

type dnScanInput struct {
	SkuID string  `json:"sku_id"`
	BinID string  `json:"bin_id"`
	LPN   string  `json:"lpn"`
	Qty   float64 `json:"qty"`
}

// rmaCreateReq 创建 RMA 的请求。
type rmaCreateReq struct {
	DnID  string       `json:"dn_id"`
	Type  string       `json:"type"`
	Lines []rmaLineReq `json:"lines"`
}

type rmaLineReq struct {
	DnLineID string  `json:"dn_line_id"`
	Qty      float64 `json:"qty"`
}

// postingReq 对 DN 执行过账的请求。
type postingReq struct {
	DnID string `json:"dn_id"`
}

// docApproveReq 审批/驳回请求
type docApproveReq struct {
	DocType string `json:"doc_type"`
	DocID   string `json:"doc_id"`
}

// ==== 结构化日志与请求ID ====
func logJSON(level, message string, fields map[string]any) {
	payload := map[string]any{"level": level, "message": message}
	for k, v := range fields {
		payload[k] = v
	}
	b, _ := json.Marshal(payload)
	log.Println(string(b))
}

func ensureReqID(r *http.Request, w http.ResponseWriter) string {
	rid := r.Header.Get("X-Request-ID")
	if strings.TrimSpace(rid) == "" {
		buf := make([]byte, 16)
		_, _ = rand.Read(buf)
		rid = hex.EncodeToString(buf)
	}
	w.Header().Set("X-Request-ID", rid)
	return rid
}

// writeJSONR 成功响应并附带 X-Request-ID。
func writeJSONR(w http.ResponseWriter, r *http.Request, status int, data any) {
	rid := ensureReqID(r, w)
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	// 若是 map，可附带 requestId 字段（可选）
	if m, ok := data.(map[string]any); ok {
		if _, exists := m["requestId"]; !exists {
			m["requestId"] = rid
		}
	}
	_ = json.NewEncoder(w).Encode(data)
}

// writeErrR 统一错误响应（与 docs/API/错误码.md 对齐），包含 requestId。
func writeErrR(w http.ResponseWriter, r *http.Request, status int, code string, msg string) {
	rid := ensureReqID(r, w)
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]any{
		"code":      code,
		"message":   msg,
		"requestId": rid,
	})
}

// parseInt64Required 将字符串解析为 int64，空或非法返回错误（用于必填 ID 字段）。
func parseInt64Required(name, v string) (int64, error) {
	if strings.TrimSpace(v) == "" {
		return 0, fmt.Errorf("%s required", name)
	}
	x, err := strconv.ParseInt(v, 10, 64)
	if err != nil {
		return 0, fmt.Errorf("%s invalid", name)
	}
	return x, nil
}

// validatePositive 用于数量/金额等需大于 0 的字段校验。
func validatePositive(name string, f float64) error {
	if f <= 0 {
		return fmt.Errorf("%s must be > 0", name)
	}
	return nil
}

// main 初始化数据库连接并注册路由。
func main() {
	_ = godotenv.Load()
	user := getenv("DB_USER", "jxcnewcursord")
	pass := getenv("DB_PASS", "t2sCJnfhZDkhLi7C")
	host := getenv("DB_HOST", "127.0.0.1")
	port := getenv("DB_PORT", "3306")
	dbName := getenv("DB_NAME", "jxcnewcursord")
	dsn := fmt.Sprintf("%s:%s@tcp(%s:%s)/%s?parseTime=true&charset=utf8mb4,utf8", user, pass, host, port, dbName)
	db, err := sql.Open("mysql", dsn)
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()

	s := &server{db: db}
	// 路由注册（非 GET 请求启用幂等中间件）
	http.HandleFunc("/healthz", s.handleHealth)
	http.HandleFunc("/v1/login", s.handleLogin)
	// 审批流
	http.Handle("/v1/doc/approve", s.withIdem(http.HandlerFunc(s.handleDocApprove)))
	http.Handle("/v1/doc/reject", s.withIdem(http.HandlerFunc(s.handleDocReject)))
	http.Handle("/v1/inventory", s.withIdem(http.HandlerFunc(s.handleInventory)))
	http.Handle("/v1/so", s.withIdem(http.HandlerFunc(s.handleSOCreate)))
	http.Handle("/v1/sd", s.withIdem(http.HandlerFunc(s.handleSDGenerate)))
	http.Handle("/v1/wt", s.withIdem(http.HandlerFunc(s.handleWTCreate)))
	http.Handle("/v1/dn", s.withIdem(http.HandlerFunc(s.handleDNCreate)))
	http.Handle("/v1/rma", s.withIdem(http.HandlerFunc(s.handleRMACreate)))
	http.Handle("/v1/postings", s.withIdem(http.HandlerFunc(s.handlePostingCreate)))

	addr := getenv("HTTP_ADDR", ":8080")
	log.Printf("listening on %s", addr)
	log.Fatal(http.ListenAndServe(addr, nil))
}

// handleHealth 健康检查。
// 作用：用于存活探针与基本连通性验证。
func (s *server) handleHealth(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/healthz", "method": r.Method, "requestId": rid})
	writeJSONR(w, r, http.StatusOK, map[string]any{"status": "ok"})
}

// handleLogin 最小登录：返回演示用 JWT，生产中需对接 rbac_user 密码哈希
func (s *server) handleLogin(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req struct {
		Username string `json:"username"`
		Password string `json:"password"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	if strings.TrimSpace(req.Username) == "" || strings.TrimSpace(req.Password) == "" {
		writeErrR(w, r, http.StatusUnauthorized, "ERR_UNAUTHORIZED", "bad credentials")
		return
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"sub":  req.Username,
		"role": "admin",
	})
	sgn, _ := token.SignedString(jwtSecret)
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"token": sgn}})
}

// handleInventory 库存查询（支持按 sku_id/warehouse_id 过滤）。
// 查询说明：
// - 基表：inventory（强一致账户）
// - 字段：仓/库位/SKU/批次/LPN/质量/物理/预留/可用（计算列）
// - 过滤：sku_id=?、warehouse_id=?（可选）
func (s *server) handleInventory(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	sku := r.URL.Query().Get("sku_id")
	wh := r.URL.Query().Get("warehouse_id")
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/inventory", "method": r.Method, "requestId": rid, "sku_id": sku, "warehouse_id": wh})
	// 构建查询：从 inventory 读取明细并计算可用数量（qty_physical-qty_reserved）
	q := `SELECT i.warehouse_id, i.bin_id, i.sku_id,
	             m.sku_code, m.name, m.brand, m.category,
	             u.code AS uom_code,
	             i.batch_id, i.lpn, i.quality_status,
	             i.qty_physical, i.qty_reserved,
	             (i.qty_physical - i.qty_reserved) AS qty_available
	      FROM inventory i
	      LEFT JOIN material m ON m.id = i.sku_id
	      LEFT JOIN uom u ON u.id = m.default_uom_id
	      WHERE 1=1`
	var args []any
	if sku != "" {
		q += " AND sku_id=?" // 按 SKU 过滤
		args = append(args, sku)
	}
	if wh != "" {
		q += " AND warehouse_id=?" // 按仓库过滤
		args = append(args, wh)
	}
	logJSON("info", "db_query", map[string]any{"requestId": rid, "table": "inventory", "filters": map[string]any{"sku_id": sku, "warehouse_id": wh}})
	rows, err := s.db.Query(q, args...)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	defer rows.Close()
	var out []invRow
	for rows.Next() {
		var rrow invRow
		if err := rows.Scan(&rrow.WarehouseID, &rrow.BinID, &rrow.SkuID, &rrow.SkuCode, &rrow.SkuName, &rrow.Brand, &rrow.Category, &rrow.UomCode, &rrow.BatchID, &rrow.LPN, &rrow.Quality, &rrow.QtyPhysical, &rrow.QtyReserved, &rrow.QtyAvail); err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		out = append(out, rrow)
	}
	if err := rows.Err(); err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"items": out}})
}

// handleSOCreate 创建销售订单（SO）。
// 作用：写入 doc_header/doc_line，用于后续 SD 拆单。
// 说明：示例未做价格/税校验；生产中需补齐校验与审批。
func (s *server) handleSOCreate(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/so", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req soCreateReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	// 输入校验：currency 必填；lines 至少 1 条；每行 qty>0、price>=0，sku_id/uom_id 合法
	if strings.TrimSpace(req.Currency) == "" {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "currency required")
		return
	}
	if len(req.Lines) == 0 {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "lines required")
		return
	}
	for i, ln := range req.Lines {
		if err := validatePositive(fmt.Sprintf("lines[%d].qty", i), ln.Qty); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
		if ln.Price < 0 {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", fmt.Sprintf("lines[%d].price must be >= 0", i))
			return
		}
		if _, err := parseInt64Required(fmt.Sprintf("lines[%d].sku_id", i), ln.SkuID); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
		if strings.TrimSpace(ln.UomID) != "" {
			if _, err := strconv.ParseInt(ln.UomID, 10, 64); err != nil {
				writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", fmt.Sprintf("lines[%d].uom_id invalid", i))
				return
			}
		}
	}
	var counterpartyID sql.NullInt64
	if id, err := strconv.ParseInt(req.Counterparty, 10, 64); err == nil {
		counterpartyID = sql.NullInt64{Int64: id, Valid: true}
	}
	logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "doc_header", "op": "insert", "doc_type": "SO"})
	res, err := s.db.Exec(`INSERT INTO doc_header(doc_type, org_id, status, currency, rate, counterparty_id, created_at, updated_at) VALUES('SO', NULL, 'submitted', ?, 1, ?, NOW(), NOW())`, req.Currency, counterpartyID)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	hID, _ := res.LastInsertId()
	for _, ln := range req.Lines {
		skuID, _ := strconv.ParseInt(ln.SkuID, 10, 64)
		uomID, _ := strconv.ParseInt(ln.UomID, 10, 64)
		logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "doc_line", "op": "insert", "header_id": hID, "sku_id": skuID})
		_, err = s.db.Exec(`INSERT INTO doc_line(header_id, sku_id, qty, uom_id, price, created_at, updated_at) VALUES(?,?,?,?,?, NOW(), NOW())`, hID, skuID, ln.Qty, sqlNullInt(uomID), ln.Price)
		if err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"so_id": hID}})
}

// handleSDGenerate 基于 SO 行生成 SD（策略简化为按首仓）。
// 查询与写入说明：
// - 读取 doc_line（SO 行）获取 sku/qty/uom/建议仓
// - 若未指定仓，回退选择首个仓库
// - 将切分结果写入 sd_line，并置状态 created
func (s *server) handleSDGenerate(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/sd", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req sdGenReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	soID, err := parseInt64Required("so_id", req.SoID)
	if err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	// 审批校验：SO 必须为 approved
	var st string
	if err := s.db.QueryRow(`SELECT status FROM doc_header WHERE id=? AND doc_type='SO'`, soID).Scan(&st); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "SO not found")
		return
	}
	if st != "approved" {
		writeErrR(w, r, http.StatusConflict, "ERR_CONFLICT", "SO not approved")
		return
	}
	logJSON("info", "db_query", map[string]any{"requestId": rid, "table": "doc_line", "filters": map[string]any{"header_id": soID}})
	rows, err := s.db.Query(`SELECT id, sku_id, qty, uom_id, COALESCE(warehouse_id,0) as wh FROM doc_line WHERE header_id=?`, soID)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	defer rows.Close()
	var n int64
	for rows.Next() {
		var lineID, skuID, uomID, whID sql.NullInt64
		var qty float64
		if err := rows.Scan(&lineID, &skuID, &qty, &uomID, &whID); err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		warehouseID := whID.Int64
		if warehouseID == 0 {
			_ = s.db.QueryRow(`SELECT id FROM warehouse ORDER BY id LIMIT 1`).Scan(&warehouseID)
		}
		logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "sd_line", "op": "insert", "so_header_id": soID, "so_line_id": lineID.Int64, "warehouse_id": warehouseID, "sku_id": skuID.Int64})
		_, err = s.db.Exec(`INSERT INTO sd_line(so_header_id, so_line_id, warehouse_id, sku_id, qty, uom_id, status, created_at, updated_at) VALUES(?,?,?,?,?,?, 'created', NOW(), NOW())`, soID, lineID.Int64, warehouseID, skuID.Int64, qty, uomID)
		if err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		n++
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"sd_created": n}})
}

// handleWTCreate 根据 SD 生成 WT（示例：按仓库首个库位创建拣货任务）。
// 查询与写入说明：
// - 读取 sd_line（status=created）获取 wh/sku/qty
// - 选择该仓库下首个 bin 作为 from_bin
// - 写入 wt_task（type=pick，status=pending）
func (s *server) handleWTCreate(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/wt", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req wtCreateReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	soID, err := parseInt64Required("sd_id", req.SdID)
	if err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	logJSON("info", "db_query", map[string]any{"requestId": rid, "table": "sd_line", "filters": map[string]any{"so_header_id": soID, "status": "created"}})
	rows, err := s.db.Query(`SELECT warehouse_id, sku_id, qty FROM sd_line WHERE so_header_id=? AND status='created'`, soID)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	defer rows.Close()
	var n int64
	for rows.Next() {
		var wh, sku sql.NullInt64
		var qty float64
		if err := rows.Scan(&wh, &sku, &qty); err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		var fromBin sql.NullInt64
		_ = s.db.QueryRow(`SELECT id FROM bin WHERE warehouse_id=? ORDER BY id LIMIT 1`, wh.Int64).Scan(&fromBin)
		logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "wt_task", "op": "insert", "from_bin_id": fromBin.Int64, "sku_id": sku.Int64, "qty": qty})
		_, err = s.db.Exec(`INSERT INTO wt_task(type, from_bin_id, to_bin_id, sku_id, lpn, qty, priority, status, created_at, updated_at) VALUES('pick', ?, NULL, ?, NULL, ?, 5, 'pending', NOW(), NOW())`, fromBin, sku, qty)
		if err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		n++
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"wt_created": n}})
}

// handleDNCreate 复核台扫码生成 DN（仅插入 DN 头/行，不做扣减）。
// 写入说明：
// - 先插入 dn_header（status=created）
// - 循环扫码行插入 dn_line（posted_flag=0）
func (s *server) handleDNCreate(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/dn", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req dnCreateReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	// 输入校验：至少一条扫码；各字段合法且 qty>0
	if len(req.Scans) == 0 {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "scans required")
		return
	}
	for i, sc := range req.Scans {
		if _, err := parseInt64Required(fmt.Sprintf("scans[%d].sku_id", i), sc.SkuID); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
		if _, err := parseInt64Required(fmt.Sprintf("scans[%d].bin_id", i), sc.BinID); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
		if err := validatePositive(fmt.Sprintf("scans[%d].qty", i), sc.Qty); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
	}
	logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "dn_header", "op": "insert"})
	res, err := s.db.Exec(`INSERT INTO dn_header(sd_header_id, status, created_at, updated_at) VALUES(NULL, 'created', NOW(), NOW())`)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	dnID, _ := res.LastInsertId()
	for _, sc := range req.Scans {
		skuID, _ := strconv.ParseInt(sc.SkuID, 10, 64)
		binID, _ := strconv.ParseInt(sc.BinID, 10, 64)
		logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "dn_line", "op": "insert", "dn_header_id": dnID, "sku_id": skuID, "bin_id": binID, "qty": sc.Qty})
		_, err = s.db.Exec(`INSERT INTO dn_line(dn_header_id, sd_line_id, sku_id, lpn, bin_id, qty, posted_flag, created_at, updated_at) VALUES(?, NULL, ?, NULLIF(?,''), ?, ?, 0, NOW(), NOW())`, dnID, skuID, sc.LPN, binID, sc.Qty)
		if err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"dn_id": dnID}})
}

// handleRMACreate 创建 RMA（退/换/修），示例：基于 DN 行复制 sku 与数量。
// 查询与写入说明：
// - 插入 rma_header（status=created）
// - 基于传入 dn_line_id 从 dn_line 读取 sku_id，插入 rma_line
func (s *server) handleRMACreate(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/rma", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req rmaCreateReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	if strings.TrimSpace(req.DnID) == "" {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "dn_id required")
		return
	}
	if len(req.Lines) == 0 {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "lines required")
		return
	}
	for i, ln := range req.Lines {
		if _, err := parseInt64Required(fmt.Sprintf("lines[%d].dn_line_id", i), ln.DnLineID); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
		if err := validatePositive(fmt.Sprintf("lines[%d].qty", i), ln.Qty); err != nil {
			writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
			return
		}
	}
	logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "rma_header", "op": "insert"})
	res, err := s.db.Exec(`INSERT INTO rma_header(dn_header_id, type, status, created_at, updated_at) VALUES(?, ?, 'created', NOW(), NOW())`, req.DnID, strings.ToLower(req.Type))
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	rmaID, _ := res.LastInsertId()
	for _, ln := range req.Lines {
		dnLineID, _ := strconv.ParseInt(ln.DnLineID, 10, 64)
		logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "rma_line", "op": "insert", "rma_header_id": rmaID, "dn_line_id": dnLineID, "qty": ln.Qty})
		_, err = s.db.Exec(`INSERT INTO rma_line(rma_header_id, dn_line_id, sku_id, qty, created_at, updated_at) SELECT ?, ?, sku_id, ?, NOW(), NOW() FROM dn_line WHERE id=?`, rmaID, dnLineID, ln.Qty, dnLineID)
		if err != nil {
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"rma_id": rmaID}})
}

// handleDocApprove 将指定单据置为 approved（最小版）。
// 支持：SO。重复审批返回冲突。
func (s *server) handleDocApprove(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/doc/approve", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req docApproveReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	if strings.ToUpper(strings.TrimSpace(req.DocType)) != "SO" {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "unsupported doc_type")
		return
	}
	id, err := parseInt64Required("doc_id", req.DocID)
	if err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	res, err := s.db.Exec(`UPDATE doc_header SET status='approved', updated_at=NOW() WHERE id=? AND doc_type='SO' AND status='submitted'`, id)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		writeErrR(w, r, http.StatusConflict, "ERR_CONFLICT", "not in submitted state or not found")
		return
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"doc_type": "SO", "doc_id": id, "status": "approved"}})
}

// handleDocReject 将指定单据置为 rejected（最小版）。
func (s *server) handleDocReject(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/doc/reject", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req docApproveReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	if strings.ToUpper(strings.TrimSpace(req.DocType)) != "SO" {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", "unsupported doc_type")
		return
	}
	id, err := parseInt64Required("doc_id", req.DocID)
	if err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	res, err := s.db.Exec(`UPDATE doc_header SET status='rejected', updated_at=NOW() WHERE id=? AND doc_type='SO' AND status='submitted'`, id)
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		writeErrR(w, r, http.StatusConflict, "ERR_CONFLICT", "not in submitted state or not found")
		return
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"doc_type": "SO", "doc_id": id, "status": "rejected"}})
}

// handlePostingCreate 对 DN 执行过账（事务内）：
// 步骤：
// 1) 读取 dn_line 联表 bin 得到 warehouse_id（为扣减寻找账户维度）
// 2) 循环行调用存储过程 sp_inventory_deduct（ref_doc+ref_line 幂等去重）
// 3) 为每条行写入 posting_entry（简化金额=0，后续可基于价格回填）
// 4) 更新 dn_header.posted_flag=1，status='posted'
// 事务边界：整个操作在单事务内，任一步失败将回滚。
func (s *server) handlePostingCreate(w http.ResponseWriter, r *http.Request) {
	rid := ensureReqID(r, w)
	logJSON("info", "request_start", map[string]any{"endpoint": "/v1/postings", "method": r.Method, "requestId": rid})
	if r.Method != http.MethodPost {
		writeErrR(w, r, http.StatusMethodNotAllowed, "ERR_BAD_REQUEST", "method not allowed")
		return
	}
	var req postingReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	dnID, err := parseInt64Required("dn_id", req.DnID)
	if err != nil {
		writeErrR(w, r, http.StatusBadRequest, "ERR_BAD_REQUEST", err.Error())
		return
	}
	logJSON("info", "db_tx_begin", map[string]any{"requestId": rid})
	tx, err := s.db.Begin()
	if err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	defer func() {
		if p := recover(); p != nil {
			_ = tx.Rollback()
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", "panic")
		}
	}()
	logJSON("info", "db_query", map[string]any{"requestId": rid, "table": "dn_line", "filters": map[string]any{"dn_header_id": dnID}})
	rows, err := tx.Query(`SELECT dl.id, dl.sku_id, dl.bin_id, IFNULL(b.warehouse_id,0) as wh, dl.lpn, dl.qty, dl.sd_line_id FROM dn_line dl LEFT JOIN bin b ON b.id=dl.bin_id WHERE dl.dn_header_id=?`, dnID)
	if err != nil {
		_ = tx.Rollback()
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	defer rows.Close()
	var count int64
	for rows.Next() {
		var lineID, skuID, binID, whID, sdLineID sql.NullInt64
		var lpn sql.NullString
		var qty float64
		if err := rows.Scan(&lineID, &skuID, &binID, &whID, &lpn, &qty, &sdLineID); err != nil {
			_ = tx.Rollback()
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		sameLpn := ""
		if lpn.Valid {
			sameLpn = lpn.String
		}
		didem := fmt.Sprintf("DN-%d-%d-DEDUCT", dnID, lineID.Int64)
		refDoc := fmt.Sprintf("DN:%d", dnID)
		refLine := fmt.Sprintf("%d", lineID.Int64)
		if err := s.inventoryDeductTx(tx, didem, whID.Int64, binID.Int64, skuID.Int64, "", "", sameLpn, qty, refDoc, refLine); err != nil {
			_ = tx.Rollback()
			writeErrR(w, r, http.StatusConflict, "ERR_CONFLICT", err.Error())
			return
		}
		// 计算金额：优先通过 sd_line -> so_line(doc_line) -> doc_header 拿到 price/currency/rate/counterparty
		var amountOrig, amountBase float64
		var currency string
		var rate float64 = 1
		var counterpartyID sql.NullInt64
		if sdLineID.Valid && sdLineID.Int64 > 0 {
			logJSON("info", "db_query", map[string]any{"requestId": rid, "table": "sd_line/doc_line/doc_header", "filters": map[string]any{"sd_line_id": sdLineID.Int64}})
			// price 与币种来源：doc_line/ doc_header；amount_base = price*qty*rate
			var price float64
			if err := tx.QueryRow(`SELECT IFNULL(dl.price,0) as price, IFNULL(dh.currency,'CNY') as currency, IFNULL(dh.rate,1) as rate, dh.counterparty_id
				FROM sd_line s
				JOIN doc_line dl ON dl.id=s.so_line_id
				JOIN doc_header dh ON dh.id=dl.header_id
				WHERE s.id=?`, sdLineID.Int64).Scan(&price, &currency, &rate, &counterpartyID); err != nil {
				// 查价失败则置 0（不中断过账）
				logJSON("error", "price_lookup_failed", map[string]any{"requestId": rid, "sd_line_id": sdLineID.Int64, "error": err.Error()})
			} else {
				amountOrig = price * qty
				amountBase = amountOrig * rate
			}
		}
		logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "posting_entry", "op": "insert", "dn_line_id": lineID.Int64, "amount": amountBase})
		if _, err := tx.Exec(`INSERT INTO posting_entry(doc_type, event, debit_acct, credit_acct, amount, dimension, created_at) VALUES('DN','ship_posted','AR','Revenue',?, JSON_OBJECT('dn_line', ?), NOW())`, amountBase, lineID.Int64); err != nil {
			_ = tx.Rollback()
			writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
			return
		}
		// 若拿到往来与币种信息，则写 AR 条目
		if counterpartyID.Valid && amountOrig > 0 {
			logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "ar_ap_entry", "op": "insert", "amount_orig": amountOrig, "amount_base": amountBase})
			if _, err := tx.Exec(`INSERT INTO ar_ap_entry(type, counterparty_id, amount_orig, amount_base, open_amount, currency, rate, due_date, status, ref_doc, created_at, updated_at)
				VALUES('AR', ?, ?, ?, ?, ?, ?, NULL, 'open', ?, NOW(), NOW())`, counterpartyID, amountOrig, amountBase, amountBase, currency, rate, refDoc); err != nil {
				_ = tx.Rollback()
				writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
				return
			}
		}
		count++
	}
	if err := rows.Err(); err != nil {
		_ = tx.Rollback()
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	logJSON("info", "db_exec", map[string]any{"requestId": rid, "table": "dn_header", "op": "update", "id": dnID, "posted_flag": 1})
	if _, err := tx.Exec(`UPDATE dn_header SET posted_flag=1, status='posted', updated_at=NOW() WHERE id=?`, dnID); err != nil {
		_ = tx.Rollback()
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	if err := tx.Commit(); err != nil {
		writeErrR(w, r, http.StatusInternalServerError, "ERR_INTERNAL", err.Error())
		return
	}
	writeJSONR(w, r, http.StatusOK, map[string]any{"code": "OK", "data": map[string]any{"posted_lines": count}})
}

// inventoryDeductTx 库存扣减（单行，事务内调用）。
// 行为一致性：
// - 若 useSP=true：调用存储过程 sp_inventory_deduct（内含乐观锁/幂等等）；
// - 若 useSP=false：使用 Go 事务实现同等逻辑：
//  1. 以 (wh,bin,sku,batch,serial,lpn,quality) 唯一维度 SELECT ... FOR UPDATE 锁定
//  2. 若不存在 → 返回错误
//  3. 校验 qty_physical 是否足够
//  4. 乐观锁更新（WHERE id=? AND version=? AND qty_physical>=?），并回写 version+1
//  5. 写入 inventory_ledger（qty_delta 为负）
func (s *server) inventoryDeductTx(tx *sql.Tx, idemKey string, warehouseID, binID, skuID int64, batchID, serialNo, lpn string, qty float64, refDoc, refLine string) error {
	if useSP {
		logJSON("info", "db_call", map[string]any{"proc": "sp_inventory_deduct", "warehouse_id": warehouseID, "bin_id": binID, "sku_id": skuID, "qty": qty, "ref_doc": refDoc, "ref_line": refLine})
		_, err := tx.Exec("CALL sp_inventory_deduct(?,?,?,?,?,?,?,?,?,?)", idemKey, warehouseID, binID, skuID, batchID, serialNo, lpn, qty, refDoc, refLine)
		return err
	}
	// Go 实现
	logJSON("info", "db_lock", map[string]any{"table": "inventory", "warehouse_id": warehouseID, "bin_id": binID, "sku_id": skuID, "lpn": lpn})
	var invID, ver int64
	var qtyPhysical float64
	// batch/serial/lpn 的空值等价处理需与表的唯一索引一致
	qSel := `SELECT id, version, qty_physical FROM inventory
		WHERE warehouse_id=? AND bin_id=? AND sku_id=?
		  AND IFNULL(batch_id,'')=IFNULL(NULLIF(?,''),'')
		  AND IFNULL(serial_no,'')=IFNULL(NULLIF(?,''),'')
		  AND IFNULL(lpn,'')=IFNULL(NULLIF(?,''),'')
		FOR UPDATE`
	if err := tx.QueryRow(qSel, warehouseID, binID, skuID, batchID, serialNo, lpn).Scan(&invID, &ver, &qtyPhysical); err != nil {
		if err == sql.ErrNoRows {
			return fmt.Errorf("inventory not found")
		}
		return err
	}
	if qtyPhysical < qty {
		return fmt.Errorf("insufficient inventory")
	}
	logJSON("info", "db_update", map[string]any{"table": "inventory", "id": invID, "qty_delta": -qty})
	res, err := tx.Exec(`UPDATE inventory
		SET qty_physical = qty_physical - ?,
		    qty_reserved = CASE WHEN qty_reserved >= ? THEN qty_reserved - ? ELSE qty_reserved END,
		    version = version + 1,
		    updated_at = NOW()
		WHERE id=? AND version=? AND qty_physical >= ?`, qty, qty, qty, invID, ver, qty)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return fmt.Errorf("concurrency conflict")
	}
	logJSON("info", "db_exec", map[string]any{"table": "inventory_ledger", "sku_id": skuID, "warehouse_id": warehouseID, "bin_id": binID, "qty_delta": -qty})
	if _, err := tx.Exec(`INSERT INTO inventory_ledger(sku_id, warehouse_id, bin_id, batch_id, lpn, qty_delta, cost_delta, ref_doc, ref_line, created_at)
		VALUES(?, ?, ?, NULLIF(?,''), NULLIF(?,''), ?, NULL, ?, ?, NOW())`, skuID, warehouseID, binID, batchID, lpn, -qty, refDoc, refLine); err != nil {
		return err
	}
	return nil
}

// withIdem 简易幂等中间件：对非 GET 请求读取 Idempotency-Key，
// 插入 http_idem（唯一键冲突→409），随后放行到业务处理。
func (s *server) withIdem(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		// 允许跨域，便于前端（含 Electron 渲染进程）访问
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Idempotency-Key, X-Request-ID, Authorization")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		// 简易认证：公开端点外，对非 GET 写请求要求 Bearer Token
		if r.URL.Path != "/healthz" && r.URL.Path != "/v1/login" && r.Method != http.MethodGet {
			auth := r.Header.Get("Authorization")
			if !strings.HasPrefix(auth, "Bearer ") {
				writeErrR(w, r, http.StatusUnauthorized, "ERR_UNAUTHORIZED", "missing bearer token")
				return
			}
			_, err := jwt.Parse(strings.TrimPrefix(auth, "Bearer "), func(t *jwt.Token) (any, error) {
				if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
					return nil, fmt.Errorf("unexpected signing method")
				}
				return jwtSecret, nil
			})
			if err != nil {
				writeErrR(w, r, http.StatusUnauthorized, "ERR_UNAUTHORIZED", "invalid token")
				return
			}
		}
		// 确保存在 X-Request-ID，并写入响应头
		_ = ensureReqID(r, w)
		if r.Method == http.MethodGet {
			next.ServeHTTP(w, r)
			return
		}
		key := r.Header.Get("Idempotency-Key")
		if strings.TrimSpace(key) == "" {
			next.ServeHTTP(w, r)
			return
		}
		_, err := s.db.Exec("INSERT INTO http_idem(idem_key, endpoint, created_at) VALUES(?,?,NOW())", key, r.URL.Path)
		if err != nil {
			writeErrR(w, r, http.StatusConflict, "ERR_CONFLICT", "重复的 Idempotency-Key")
			return
		}
		next.ServeHTTP(w, r)
		durMs := time.Since(start).Milliseconds()
		logJSON("info", "request_end", map[string]any{"endpoint": r.URL.Path, "method": r.Method, "durationMs": durMs})
	})
}

// getenv 带默认值的环境变量读取。
func getenv(k, def string) string {
	v := os.Getenv(k)
	if v == "" {
		return def
	}
	return v
}

// sqlNullInt 将 0 视为 NULL 以适配可空外键。
func sqlNullInt(v int64) any {
	if v == 0 {
		return nil
	}
	return v
}
