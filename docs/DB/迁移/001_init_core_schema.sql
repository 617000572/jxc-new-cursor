-- 初始化核心数据库架构（MySQL）
-- 字符集：utf8mb4；存储引擎：InnoDB；所有字段包含中文注释

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- ==========================
-- 基础信息（主数据）
-- ==========================
CREATE TABLE IF NOT EXISTS uom (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  code          VARCHAR(32) NOT NULL COMMENT '计量单位编码（如PCS/KG/BOX）',
  name          VARCHAR(64) NOT NULL COMMENT '计量单位名称',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  UNIQUE KEY uk_uom_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='计量单位';

CREATE TABLE IF NOT EXISTS material (
  id               BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  sku_code         VARCHAR(64) NOT NULL COMMENT '料号/SKU编码',
  name             VARCHAR(255) NOT NULL COMMENT '物料名称',
  category         VARCHAR(64)  NULL COMMENT '品类',
  brand            VARCHAR(64)  NULL COMMENT '品牌',
  default_uom_id   BIGINT       NULL COMMENT '默认计量单位ID',
  status           TINYINT      NOT NULL DEFAULT 1 COMMENT '状态：1启用 0停用',
  description      TEXT         NULL COMMENT '物料描述/简介',
  created_at       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_material_uom FOREIGN KEY (default_uom_id) REFERENCES uom(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='物料主数据（SKU）';
CREATE UNIQUE INDEX uk_material_sku ON material(sku_code);

CREATE TABLE IF NOT EXISTS material_attribute (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  material_id   BIGINT  NOT NULL COMMENT '物料ID',
  attr_key      VARCHAR(64) NOT NULL COMMENT '属性键',
  attr_value    VARCHAR(512) NULL COMMENT '属性值',
  unit          VARCHAR(32)  NULL COMMENT '单位（可选）',
  source        VARCHAR(64)  NULL COMMENT '来源（手工/导入/测试回写等）',
  version       INT          NOT NULL DEFAULT 1 COMMENT '属性版本',
  created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_mat_attr_material FOREIGN KEY (material_id) REFERENCES material(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='物料动态属性（EAV）';
CREATE INDEX idx_mat_attr_material ON material_attribute(material_id);
CREATE INDEX idx_mat_attr_key ON material_attribute(attr_key);

CREATE TABLE IF NOT EXISTS uom_conversion (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  material_id   BIGINT NOT NULL COMMENT '物料ID（不同物料换算比可能不同）',
  from_uom_id   BIGINT NOT NULL COMMENT '源单位ID',
  to_uom_id     BIGINT NOT NULL COMMENT '目标单位ID',
  rate          DECIMAL(20,8) NOT NULL COMMENT '换算率（1 from = rate to）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_conv_material FOREIGN KEY (material_id) REFERENCES material(id),
  CONSTRAINT fk_conv_from_uom FOREIGN KEY (from_uom_id) REFERENCES uom(id),
  CONSTRAINT fk_conv_to_uom FOREIGN KEY (to_uom_id) REFERENCES uom(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='计量单位换算';
CREATE UNIQUE INDEX uk_conv_material_uoms ON uom_conversion(material_id, from_uom_id, to_uom_id);

CREATE TABLE IF NOT EXISTS barcode (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  material_id   BIGINT NOT NULL COMMENT '物料ID',
  code          VARCHAR(128) NOT NULL COMMENT '条码（支持GS1/自定义）',
  type          VARCHAR(32)  NULL COMMENT '条码类型（EAN/UPC/GS1等）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_barcode_material FOREIGN KEY (material_id) REFERENCES material(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='物料条码';
CREATE UNIQUE INDEX uk_barcode_code ON barcode(code);
CREATE INDEX idx_barcode_material ON barcode(material_id);

CREATE TABLE IF NOT EXISTS partner (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  partner_code  VARCHAR(64) NOT NULL COMMENT '伙伴编码（客户/供应商）',
  name          VARCHAR(255) NOT NULL COMMENT '伙伴名称',
  type          ENUM('customer','supplier') NOT NULL COMMENT '类型：客户/供应商',
  tax_profile   VARCHAR(64)  NULL COMMENT '税务档案/税号',
  contact       VARCHAR(255) NULL COMMENT '联系人/电话/邮箱',
  address       VARCHAR(512) NULL COMMENT '地址',
  status        TINYINT NOT NULL DEFAULT 1 COMMENT '状态：1启用 0停用',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='业务伙伴（客户/供应商）';
CREATE UNIQUE INDEX uk_partner_code ON partner(partner_code);
CREATE INDEX idx_partner_type ON partner(type);

CREATE TABLE IF NOT EXISTS warehouse (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  org_id        BIGINT NULL COMMENT '组织ID（多组织）',
  code          VARCHAR(64) NOT NULL COMMENT '仓库编码',
  name          VARCHAR(255) NOT NULL COMMENT '仓库名称',
  status        TINYINT NOT NULL DEFAULT 1 COMMENT '状态：1启用 0停用',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  UNIQUE KEY uk_warehouse_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仓库';

CREATE TABLE IF NOT EXISTS bin (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  warehouse_id  BIGINT NOT NULL COMMENT '所属仓库ID',
  code          VARCHAR(64) NOT NULL COMMENT '库位编码/储格编码',
  type          VARCHAR(32) NULL COMMENT '库位类型（拣选/存储/暂存等）',
  quality_zone  VARCHAR(32) NULL COMMENT '质量区域（合格/待检/不合格/冻结）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_bin_wh FOREIGN KEY (warehouse_id) REFERENCES warehouse(id),
  UNIQUE KEY uk_bin_wh_code (warehouse_id, code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库位/储格';

CREATE TABLE IF NOT EXISTS price_list (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  name          VARCHAR(128) NOT NULL COMMENT '价目表名称',
  scope         VARCHAR(64)  NULL COMMENT '适用范围（渠道/客户/区域）',
  currency      VARCHAR(16)  NOT NULL DEFAULT 'CNY' COMMENT '币种',
  start_at      DATETIME NULL COMMENT '生效时间',
  end_at        DATETIME NULL COMMENT '失效时间',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='价目表';

CREATE TABLE IF NOT EXISTS price_item (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  price_list_id BIGINT NOT NULL COMMENT '价目表ID',
  material_id   BIGINT NOT NULL COMMENT '物料ID',
  tier_min_qty  DECIMAL(20,6) NOT NULL DEFAULT 1 COMMENT '阶梯起始数量',
  price         DECIMAL(20,6) NOT NULL COMMENT '单价（含/不含税取决于税档）',
  currency      VARCHAR(16) NOT NULL DEFAULT 'CNY' COMMENT '币种',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_price_item_pl FOREIGN KEY (price_list_id) REFERENCES price_list(id),
  CONSTRAINT fk_price_item_mat FOREIGN KEY (material_id) REFERENCES material(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='价目表条目';
CREATE INDEX idx_price_item_pl ON price_item(price_list_id);
CREATE INDEX idx_price_item_mat ON price_item(material_id);

CREATE TABLE IF NOT EXISTS tax_profile (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  name          VARCHAR(128) NOT NULL COMMENT '税档名称',
  rate          DECIMAL(10,4) NOT NULL DEFAULT 0 COMMENT '税率（百分比）',
  mode          ENUM('inclusive','exclusive') NOT NULL DEFAULT 'exclusive' COMMENT '税内/税外',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='税务档案';

-- ==========================
-- 单据头/行（统一文档模型）
-- ==========================
CREATE TABLE IF NOT EXISTS doc_header (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  doc_type      VARCHAR(32) NOT NULL COMMENT '单据类型（SO/PO/SD/DO/DN/IN/RMA等）',
  org_id        BIGINT NULL COMMENT '组织ID',
  status        VARCHAR(32) NOT NULL COMMENT '状态（草稿/提交/审核/执行/完成/关闭）',
  currency      VARCHAR(16) NOT NULL DEFAULT 'CNY' COMMENT '币种',
  rate          DECIMAL(20,8) NULL COMMENT '汇率（对本位币）',
  counterparty_id BIGINT NULL COMMENT '往来方ID（客户/供应商）',
  created_by    BIGINT NULL COMMENT '创建人ID',
  approved_by   BIGINT NULL COMMENT '审核人ID',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='单据头';
CREATE INDEX idx_doc_header_type ON doc_header(doc_type);
CREATE INDEX idx_doc_header_status ON doc_header(status);

CREATE TABLE IF NOT EXISTS doc_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  header_id     BIGINT NOT NULL COMMENT '单据头ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  uom_id        BIGINT NULL COMMENT '单位ID',
  price         DECIMAL(20,6) NULL COMMENT '单价',
  tax_profile_id BIGINT NULL COMMENT '税务档案ID',
  warehouse_id  BIGINT NULL COMMENT '仓库ID（目标/来源）',
  bin_id        BIGINT NULL COMMENT '库位ID',
  batch_id      VARCHAR(64) NULL COMMENT '批次号',
  serial_no     VARCHAR(128) NULL COMMENT '序列号（可区间）',
  attrs         JSON NULL COMMENT '行扩展属性（JSON）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_doc_line_header FOREIGN KEY (header_id) REFERENCES doc_header(id),
  CONSTRAINT fk_doc_line_sku FOREIGN KEY (sku_id) REFERENCES material(id),
  CONSTRAINT fk_doc_line_uom FOREIGN KEY (uom_id) REFERENCES uom(id),
  CONSTRAINT fk_doc_line_tax FOREIGN KEY (tax_profile_id) REFERENCES tax_profile(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='单据行';
CREATE INDEX idx_doc_line_header ON doc_line(header_id);
CREATE INDEX idx_doc_line_sku ON doc_line(sku_id);

-- 特化：SD/WT/DN 关键表
CREATE TABLE IF NOT EXISTS sd_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  so_header_id  BIGINT NOT NULL COMMENT '来源销售订单头ID',
  so_line_id    BIGINT NOT NULL COMMENT '来源销售订单行ID',
  warehouse_id  BIGINT NOT NULL COMMENT '分配仓库ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  batch_id      VARCHAR(64) NULL COMMENT '批次号',
  serial_range  VARCHAR(255) NULL COMMENT '序列号范围',
  qty           DECIMAL(20,6) NOT NULL COMMENT '分配数量',
  uom_id        BIGINT NULL COMMENT '单位ID',
  quality_status VARCHAR(16) NULL COMMENT '质量状态',
  lpn_hint      VARCHAR(255) NULL COMMENT '拣选建议LPN',
  bin_path      VARCHAR(255) NULL COMMENT '拣选路径/储格路径',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='发运指令行（SD）';
CREATE INDEX idx_sd_line_so ON sd_line(so_header_id, so_line_id);
CREATE INDEX idx_sd_line_sku ON sd_line(sku_id);

CREATE TABLE IF NOT EXISTS wt_task (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  type          VARCHAR(16) NOT NULL COMMENT '任务类型（pick/move/pack/check）',
  from_bin_id   BIGINT NULL COMMENT '来源库位ID',
  to_bin_id     BIGINT NULL COMMENT '目标库位ID',
  sku_id        BIGINT NULL COMMENT 'SKU/物料ID',
  lpn           VARCHAR(64) NULL COMMENT '栈板/容器LPN',
  qty           DECIMAL(20,6) NULL COMMENT '数量',
  priority      INT NOT NULL DEFAULT 5 COMMENT '优先级（1高-9低）',
  status        VARCHAR(32) NOT NULL DEFAULT 'pending' COMMENT '状态',
  robot_job_id  VARCHAR(64) NULL COMMENT 'WCS/机器人任务ID',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仓库任务（WT）';
CREATE INDEX idx_wt_type_status ON wt_task(type, status);

CREATE TABLE IF NOT EXISTS dn_header (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  sd_header_id  BIGINT NULL COMMENT '关联SD头ID（可选）',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  waybill_no    VARCHAR(64) NULL COMMENT '快递运单号',
  container_no  VARCHAR(64) NULL COMMENT '集装箱号',
  posted_flag   TINYINT NOT NULL DEFAULT 0 COMMENT '是否已过账：1是 0否',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='出库/发货单头（DN）';

CREATE TABLE IF NOT EXISTS dn_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  dn_header_id  BIGINT NOT NULL COMMENT 'DN头ID',
  sd_line_id    BIGINT NULL COMMENT '关联SD行ID（可选）',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  lpn           VARCHAR(64) NULL COMMENT 'LPN/容器码',
  bin_id        BIGINT NULL COMMENT '库位ID',
  qty           DECIMAL(20,6) NOT NULL COMMENT '出库数量',
  weight        DECIMAL(20,6) NULL COMMENT '重量（实测）',
  volume        DECIMAL(20,6) NULL COMMENT '体积（实测）',
  posted_flag   TINYINT NOT NULL DEFAULT 0 COMMENT '已过账标记',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_dn_line_header FOREIGN KEY (dn_header_id) REFERENCES dn_header(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='出库/发货单行（DN）';
CREATE INDEX idx_dn_line_dn ON dn_line(dn_header_id);
CREATE INDEX idx_dn_line_sku ON dn_line(sku_id);

-- ==========================
-- 库存与流水（强一致）
-- ==========================
CREATE TABLE IF NOT EXISTS inventory (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  warehouse_id  BIGINT NOT NULL COMMENT '仓库ID',
  bin_id        BIGINT NOT NULL COMMENT '库位ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  batch_id      VARCHAR(64) NULL COMMENT '批次号',
  serial_no     VARCHAR(128) NULL COMMENT '序列号',
  lpn           VARCHAR(64) NULL COMMENT '栈板/容器LPN',
  qty_physical  DECIMAL(20,6) NOT NULL DEFAULT 0 COMMENT '物理数量',
  qty_reserved  DECIMAL(20,6) NOT NULL DEFAULT 0 COMMENT '预留数量',
  quality_status VARCHAR(16) NOT NULL DEFAULT 'qualified' COMMENT '质量状态（qualified/pending/rejected/frozen）',
  sample_flag   TINYINT NOT NULL DEFAULT 0 COMMENT '是否样品库存：1是 0否',
  version       BIGINT NOT NULL DEFAULT 0 COMMENT '乐观锁版本号',
  expiry_date   DATE NULL COMMENT '有效期（可选）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  -- 规范化列用于唯一索引：将 NULL 视为 '' 实现“空值等价”
  batch_id_norm VARCHAR(64) GENERATED ALWAYS AS (COALESCE(batch_id, '')) STORED,
  serial_no_norm VARCHAR(128) GENERATED ALWAYS AS (COALESCE(serial_no, '')) STORED,
  lpn_norm VARCHAR(64) GENERATED ALWAYS AS (COALESCE(lpn, '')) STORED,
  UNIQUE KEY uk_inventory_unique (warehouse_id, bin_id, sku_id, batch_id_norm, serial_no_norm, lpn_norm, quality_status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库存账户（强一致）';
CREATE INDEX idx_inventory_sku_wh ON inventory(sku_id, warehouse_id);
CREATE INDEX idx_inventory_expiry ON inventory(expiry_date);

CREATE TABLE IF NOT EXISTS reservation (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  reserved_key  VARCHAR(128) NOT NULL COMMENT '幂等/预留唯一键（如SO+行+版本）',
  warehouse_id  BIGINT NOT NULL COMMENT '仓库ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  batch_id      VARCHAR(64) NULL COMMENT '批次号（可选）',
  lpn           VARCHAR(64) NULL COMMENT 'LPN（可选）',
  qty           DECIMAL(20,6) NOT NULL COMMENT '预留数量',
  expire_at     DATETIME NULL COMMENT '过期时间',
  ref_doc       VARCHAR(64) NULL COMMENT '来源单据号',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  UNIQUE KEY uk_reservation_key (reserved_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库存预留';
CREATE INDEX idx_reservation_sku_wh ON reservation(sku_id, warehouse_id);

CREATE TABLE IF NOT EXISTS inventory_ledger (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  warehouse_id  BIGINT NOT NULL COMMENT '仓库ID',
  bin_id        BIGINT NULL COMMENT '库位ID',
  batch_id      VARCHAR(64) NULL COMMENT '批次号',
  lpn           VARCHAR(64) NULL COMMENT 'LPN',
  qty_delta     DECIMAL(20,6) NOT NULL COMMENT '数量变动（正入负出）',
  cost_delta    DECIMAL(20,6) NULL COMMENT '成本变动（可选）',
  ref_doc       VARCHAR(64) NOT NULL COMMENT '关联单据号',
  ref_line      VARCHAR(64) NULL COMMENT '关联单据行号',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  KEY idx_ledger_time (created_at),
  KEY idx_ledger_sku_wh (sku_id, warehouse_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库存流水（强一致账）';

CREATE TABLE IF NOT EXISTS inventory_snapshot (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  warehouse_id  BIGINT NOT NULL COMMENT '仓库ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  as_of         DATETIME NOT NULL COMMENT '快照时间',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  KEY idx_snapshot_time (as_of),
  KEY idx_snapshot_sku_wh (sku_id, warehouse_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库存快照（报表/对账）';

-- ==========================
-- 财务与成本
-- ==========================
CREATE TABLE IF NOT EXISTS ar_ap_entry (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  type          ENUM('AR','AP') NOT NULL COMMENT '类型：AR应收/AP应付',
  counterparty_id BIGINT NOT NULL COMMENT '往来方ID',
  amount_orig   DECIMAL(20,6) NOT NULL COMMENT '原币金额',
  amount_base   DECIMAL(20,6) NOT NULL COMMENT '本位币金额',
  open_amount   DECIMAL(20,6) NOT NULL COMMENT '未结金额',
  currency      VARCHAR(16) NOT NULL COMMENT '币种',
  rate          DECIMAL(20,8) NOT NULL DEFAULT 1 COMMENT '汇率',
  due_date      DATE NULL COMMENT '到期日',
  status        VARCHAR(32) NOT NULL DEFAULT 'open' COMMENT '状态：open/closed/partial',
  ref_doc       VARCHAR(64) NOT NULL COMMENT '来源单据号',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='应收应付条目';
CREATE INDEX idx_arap_counterparty ON ar_ap_entry(counterparty_id);

CREATE TABLE IF NOT EXISTS posting_entry (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  doc_type      VARCHAR(32) NOT NULL COMMENT '单据类型',
  event         VARCHAR(64) NOT NULL COMMENT '事件（发货过账/收款/付款/开票）',
  debit_acct    VARCHAR(64) NOT NULL COMMENT '借方科目',
  credit_acct   VARCHAR(64) NOT NULL COMMENT '贷方科目',
  amount        DECIMAL(20,6) NOT NULL COMMENT '金额（本位币）',
  dimension     JSON NULL COMMENT '辅助核算维度',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='过账分录';
CREATE INDEX idx_posting_type_event ON posting_entry(doc_type, event);

CREATE TABLE IF NOT EXISTS gl_map (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  doc_type      VARCHAR(32) NOT NULL COMMENT '单据类型',
  event         VARCHAR(64) NOT NULL COMMENT '事件',
  debit_acct    VARCHAR(64) NOT NULL COMMENT '借方科目',
  credit_acct   VARCHAR(64) NOT NULL COMMENT '贷方科目',
  dimension_template JSON NULL COMMENT '维度模板（JSON）'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='分录模板映射';
CREATE UNIQUE INDEX uk_gl_map ON gl_map(doc_type, event);

-- ==========================
-- 安全与审计
-- ==========================
CREATE TABLE IF NOT EXISTS rbac_user (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  username      VARCHAR(64) NOT NULL COMMENT '用户名',
  password_hash VARCHAR(255) NOT NULL COMMENT '密码哈希',
  status        TINYINT NOT NULL DEFAULT 1 COMMENT '状态：1启用 0停用',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  UNIQUE KEY uk_user_username (username)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户';

CREATE TABLE IF NOT EXISTS rbac_role (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  code          VARCHAR(64) NOT NULL COMMENT '角色编码',
  name          VARCHAR(128) NOT NULL COMMENT '角色名称',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  UNIQUE KEY uk_role_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='角色';

CREATE TABLE IF NOT EXISTS rbac_permission (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  code          VARCHAR(128) NOT NULL COMMENT '权限编码（菜单/操作）',
  name          VARCHAR(255) NOT NULL COMMENT '权限名称',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  UNIQUE KEY uk_perm_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='权限';

CREATE TABLE IF NOT EXISTS rbac_user_role (
  user_id       BIGINT NOT NULL COMMENT '用户ID',
  role_id       BIGINT NOT NULL COMMENT '角色ID',
  PRIMARY KEY (user_id, role_id),
  CONSTRAINT fk_ur_user FOREIGN KEY (user_id) REFERENCES rbac_user(id),
  CONSTRAINT fk_ur_role FOREIGN KEY (role_id) REFERENCES rbac_role(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户-角色关联';

CREATE TABLE IF NOT EXISTS rbac_role_permission (
  role_id       BIGINT NOT NULL COMMENT '角色ID',
  permission_id BIGINT NOT NULL COMMENT '权限ID',
  PRIMARY KEY (role_id, permission_id),
  CONSTRAINT fk_rp_role FOREIGN KEY (role_id) REFERENCES rbac_role(id),
  CONSTRAINT fk_rp_perm FOREIGN KEY (permission_id) REFERENCES rbac_permission(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='角色-权限关联';

CREATE TABLE IF NOT EXISTS data_scope (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  user_id       BIGINT NOT NULL COMMENT '用户ID',
  org_id        BIGINT NULL COMMENT '组织范围',
  warehouse_id  BIGINT NULL COMMENT '仓库范围',
  customer_id   BIGINT NULL COMMENT '客户范围',
  supplier_id   BIGINT NULL COMMENT '供应商范围',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_scope_user FOREIGN KEY (user_id) REFERENCES rbac_user(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='数据权限范围';

CREATE TABLE IF NOT EXISTS audit_log (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  entity_type   VARCHAR(64) NOT NULL COMMENT '实体类型（表名/域名）',
  entity_id     VARCHAR(64) NOT NULL COMMENT '实体ID',
  actor         VARCHAR(128) NULL COMMENT '操作者',
  ip            VARCHAR(64)  NULL COMMENT '来源IP',
  device        VARCHAR(128) NULL COMMENT '设备信息',
  field         VARCHAR(128) NULL COMMENT '字段名',
  old_value     TEXT NULL COMMENT '旧值',
  new_value     TEXT NULL COMMENT '新值',
  request_id    VARCHAR(128) NULL COMMENT '请求ID（链路追踪）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  KEY idx_audit_entity (entity_type, entity_id),
  KEY idx_audit_time (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='审计日志';

SET FOREIGN_KEY_CHECKS = 1;
