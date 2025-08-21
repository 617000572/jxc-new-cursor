package main

import (
	"bufio"
	"database/sql"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"github.com/go-sql-driver/mysql"
	"github.com/joho/godotenv"
)

var nonFatalMySQLErrors = map[uint16]bool{
	1050: true, // Table already exists
	1061: true, // Duplicate key name
	1060: true, // Duplicate column name
	1062: true, // Duplicate entry
	1091: true, // Can't DROP ... check that it exists
	1146: true, // Table doesn't exist (用于跳过依赖未就绪的对象，如视图)
}

func main() {
	_ = godotenv.Load()
	user := getenv("DB_USER", "jxcnewcursord")
	pass := getenv("DB_PASS", "t2sCJnfhZDkhLi7C")
	host := getenv("DB_HOST", "127.0.0.1")
	port := getenv("DB_PORT", "3306")
	dbName := getenv("DB_NAME", "jxcnewcursord")

	dsn := fmt.Sprintf("%s:%s@tcp(%s:%s)/%s?parseTime=true&multiStatements=true&charset=utf8mb4,utf8", user, pass, host, port, dbName)
	log.Printf("connecting mysql %s@%s:%s/%s", user, host, port, dbName)
	db, err := sql.Open("mysql", dsn)
	if err != nil {
		logDBErr(err, map[string]any{"stage": "open", "dsn": maskDSN(dsn)})
		log.Fatal(err)
	}
	defer db.Close()
	if err = db.Ping(); err != nil {
		logDBErr(err, map[string]any{"stage": "ping"})
		log.Fatal(err)
	}

	if _, err := db.Exec(`CREATE TABLE IF NOT EXISTS schema_migrations (
		filename VARCHAR(255) PRIMARY KEY,
		applied_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
	)`); err != nil {
		logDBErr(err, map[string]any{"stage": "ensure_schema_migrations"})
		log.Fatal(err)
	}

	migrationsDir := getenv("MIGRATIONS_DIR", filepath.Join("..", "docs", "DB", "迁移"))
	files, err := os.ReadDir(migrationsDir)
	if err != nil {
		logDBErr(err, map[string]any{"stage": "read_dir", "dir": migrationsDir})
		log.Fatal(err)
	}
	var paths []string
	for _, f := range files {
		if f.IsDir() {
			continue
		}
		name := f.Name()
		if strings.HasSuffix(strings.ToLower(name), ".sql") {
			paths = append(paths, filepath.Join(migrationsDir, name))
		}
	}
	sort.Strings(paths)
	for _, p := range paths {
		base := filepath.Base(p)
		var exists int
		if err := db.QueryRow("SELECT COUNT(1) FROM schema_migrations WHERE filename=?", base).Scan(&exists); err != nil {
			logDBErr(err, map[string]any{"stage": "check_migration", "file": base})
			log.Fatal(err)
		}
		if exists > 0 {
			log.Printf("skip migration (already applied): %s", base)
			continue
		}
		log.Printf("running migration: %s", p)
		if err := runSQLFile(db, p); err != nil {
			logDBErr(err, map[string]any{"stage": "migrate", "file": p})
			log.Fatalf("migration failed %s: %v", p, err)
		}
		if _, err := db.Exec("INSERT INTO schema_migrations(filename) VALUES(?)", base); err != nil {
			logDBErr(err, map[string]any{"stage": "record_migration", "file": base})
			log.Fatalf("record migration failed %s: %v", base, err)
		}
	}
	log.Println("all migrations completed")
}

func getenv(k, def string) string {
	v := os.Getenv(k)
	if v == "" {
		return def
	}
	return v
}

func runSQLFile(db *sql.DB, path string) error {
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()
	var cur strings.Builder
	inProc := false
	r := bufio.NewReader(f)
	for {
		line, err := r.ReadString('\n')
		if err != nil && err != io.EOF {
			return err
		}
		trim := strings.TrimSpace(line)
		upper := strings.ToUpper(trim)
		// 忽略 DELIMITER 行
		if strings.HasPrefix(upper, "DELIMITER") {
			if err == io.EOF {
				break
			}
			continue
		}
		// 进入过程/函数块
		if !inProc && (strings.HasPrefix(upper, "CREATE PROCEDURE") || strings.HasPrefix(upper, "CREATE FUNCTION")) {
			inProc = true
		}
		cur.WriteString(line)

		if inProc {
			// 过程结束：检测 END 语句
			endLine := strings.ReplaceAll(upper, " ", "")
			if strings.HasPrefix(endLine, "END;") || strings.HasSuffix(endLine, "END;") || endLine == "END" {
				stmt := cur.String()
				cur.Reset()
				inProc = false
				if err := execStmt(db, stmt); err != nil {
					return err
				}
			}
		} else {
			// 普通语句：以 ; 结尾
			if strings.HasSuffix(trim, ";") {
				stmt := cur.String()
				cur.Reset()
				if strings.TrimSpace(stmt) != "" {
					if err := execStmt(db, stmt); err != nil {
						return err
					}
				}
			}
		}
		if err == io.EOF {
			break
		}
	}
	// 处理尾部残留
	if strings.TrimSpace(cur.String()) != "" {
		if err := execStmt(db, cur.String()); err != nil {
			return err
		}
	}
	return nil
}

func execStmt(db *sql.DB, stmt string) error {
	if _, err := db.Exec(stmt); err != nil {
		if me, ok := err.(*mysql.MySQLError); ok && nonFatalMySQLErrors[me.Number] {
			log.Printf("[migrate] skip non-fatal error %d on statement: %.80s", me.Number, stmt)
			return nil
		}
		return err
	}
	return nil
}

func logDBErr(err error, fields map[string]any) {
	payload := map[string]any{"level": "error", "module": "migrate", "message": err.Error()}
	for k, v := range fields {
		payload[k] = v
	}
	if me, ok := err.(*mysql.MySQLError); ok {
		payload["mysql_number"] = me.Number
		payload["mysql_message"] = me.Message
	}
	b, _ := json.Marshal(payload)
	log.Println(string(b))
}

func maskDSN(d string) string {
	if i := strings.Index(d, ":"); i >= 0 {
		if j := strings.Index(d, "@"); j > i {
			return d[:i+1] + "***" + d[j:]
		}
	}
	return d
}
