-- 扩展业务表（MySQL）
SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- 交货单（DO）
CREATE TABLE IF NOT EXISTS do_header (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  so_header_id  BIGINT NULL COMMENT '来源SO头ID',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  planned_at    DATETIME NULL COMMENT '计划交货时间',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='交货单头（DO）';

CREATE TABLE IF NOT EXISTS do_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  do_header_id  BIGINT NOT NULL COMMENT 'DO头ID',
  so_line_id    BIGINT NULL COMMENT '来源SO行ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  uom_id        BIGINT NULL COMMENT '单位ID',
  warehouse_id  BIGINT NULL COMMENT '建议仓库',
  bin_id        BIGINT NULL COMMENT '建议库位',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_dol_do FOREIGN KEY (do_header_id) REFERENCES do_header(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='交货单行（DO）';
CREATE INDEX idx_dol_do ON do_line(do_header_id);

-- 入库单（GRN/IN）
CREATE TABLE IF NOT EXISTS grn_header (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  po_header_id  BIGINT NULL COMMENT '来源PO头ID',
  status        VARCHAR(32) NOT NULL DEFAULT 'arrived' COMMENT '状态（到货/上架/完成）',
  received_at   DATETIME NULL COMMENT '到货时间',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='收货/入库单头（GRN）';

CREATE TABLE IF NOT EXISTS grn_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  grn_header_id BIGINT NOT NULL COMMENT 'GRN头ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  uom_id        BIGINT NULL COMMENT '单位ID',
  warehouse_id  BIGINT NULL COMMENT '上架仓库ID',
  bin_id        BIGINT NULL COMMENT '上架库位ID',
  batch_id      VARCHAR(64) NULL COMMENT '批次号',
  serial_range  VARCHAR(255) NULL COMMENT '序列号范围',
  status        VARCHAR(32) NOT NULL DEFAULT 'received' COMMENT '状态',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_grnl_grnh FOREIGN KEY (grn_header_id) REFERENCES grn_header(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='收货/入库单行（GRN）';
CREATE INDEX idx_grnl_grn ON grn_line(grn_header_id);

-- 退换修（RMA）
CREATE TABLE IF NOT EXISTS rma_header (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  dn_header_id  BIGINT NULL COMMENT '来源DN头ID',
  type          ENUM('return','replace','repair') NOT NULL COMMENT '类型：退货/换货/维修',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  reason        VARCHAR(255) NULL COMMENT '原因',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='RMA头';

CREATE TABLE IF NOT EXISTS rma_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  rma_header_id BIGINT NOT NULL COMMENT 'RMA头ID',
  dn_line_id    BIGINT NULL COMMENT '关联DN行ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU/物料ID',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  weight        DECIMAL(20,6) NULL COMMENT '重量（实测）',
  volume        DECIMAL(20,6) NULL COMMENT '体积（实测）',
  quality_after ENUM('good','second','scrap') NULL COMMENT '质检结果：良/次/报废',
  photo_urls    JSON NULL COMMENT '照片URL集合',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT fk_rmal_rmah FOREIGN KEY (rma_header_id) REFERENCES rma_header(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='RMA行';
CREATE INDEX idx_rmal_rma ON rma_line(rma_header_id);

-- 栈板合并/拆分历史
CREATE TABLE IF NOT EXISTS pallet_merge_split (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  from_lpns     JSON NOT NULL COMMENT '来源LPN列表',
  to_lpn        VARCHAR(64) NOT NULL COMMENT '目标LPN',
  reason        VARCHAR(128) NULL COMMENT '原因',
  operator      VARCHAR(128) NULL COMMENT '操作人',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='栈板合并/拆分历史';
CREATE INDEX idx_pms_to ON pallet_merge_split(to_lpn);

-- 折旧策略与条目
CREATE TABLE IF NOT EXISTS depreciation_policy (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  category      VARCHAR(64) NULL COMMENT '品类（可空）',
  warehouse_id  BIGINT NULL COMMENT '仓库（可空）',
  age_days      INT NOT NULL COMMENT '积压天数阈值',
  rate          DECIMAL(10,4) NOT NULL COMMENT '折旧费率(%)',
  action        VARCHAR(32) NOT NULL DEFAULT 'mark_down' COMMENT '后续动作（mark_down/dispose/second_sale）',
  gl_template   JSON NULL COMMENT '分录模板',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='折旧策略';
CREATE INDEX idx_depr_policy ON depreciation_policy(category, warehouse_id, age_days);

CREATE TABLE IF NOT EXISTS depreciation_entry (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  sku_id        BIGINT NOT NULL COMMENT 'SKU',
  warehouse_id  BIGINT NOT NULL COMMENT '仓库',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  rate          DECIMAL(10,4) NOT NULL COMMENT '折旧费率(%)',
  amount        DECIMAL(20,6) NOT NULL COMMENT '折旧金额',
  ref_doc       VARCHAR(64) NULL COMMENT '关联单据/策略',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='折旧条目';
CREATE INDEX idx_depr_entry ON depreciation_entry(sku_id, warehouse_id, created_at);

-- 处置单（报废/福利）与二手销售
CREATE TABLE IF NOT EXISTS disposal_order (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  type          ENUM('scrap','welfare') NOT NULL COMMENT '类型：报废/福利',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  remark        VARCHAR(255) NULL COMMENT '备注',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='处置单头';

CREATE TABLE IF NOT EXISTS disposal_line (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  disposal_id   BIGINT NOT NULL COMMENT '处置单头ID',
  sku_id        BIGINT NOT NULL COMMENT 'SKU',
  qty           DECIMAL(20,6) NOT NULL COMMENT '数量',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  CONSTRAINT fk_displ_head FOREIGN KEY (disposal_id) REFERENCES disposal_order(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='处置单行';

CREATE TABLE IF NOT EXISTS secondary_sale_order (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  buyer         VARCHAR(128) NULL COMMENT '收购方',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='二手销售单头';

-- 事件Outbox与消费幂等
CREATE TABLE IF NOT EXISTS outbox (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  topic         VARCHAR(128) NOT NULL COMMENT '主题',
  payload       JSON NOT NULL COMMENT '载荷',
  headers       JSON NULL COMMENT '头部（含幂等键/trace等）',
  status        ENUM('pending','sent','dead') NOT NULL DEFAULT 'pending' COMMENT '状态',
  retry_count   INT NOT NULL DEFAULT 0 COMMENT '重试次数',
  next_retry_at DATETIME NULL COMMENT '下次重试时间',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='事件Outbox';
CREATE INDEX idx_outbox_status ON outbox(status, next_retry_at);

CREATE TABLE IF NOT EXISTS consumer_idem (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  consumer      VARCHAR(128) NOT NULL COMMENT '消费方',
  event_id      VARCHAR(128) NOT NULL COMMENT '事件ID',
  consumed_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '消费时间',
  UNIQUE KEY uk_consumer_event (consumer, event_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='消费幂等表';

-- 运输与运单
CREATE TABLE IF NOT EXISTS waybill (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  dn_header_id  BIGINT NULL COMMENT '关联DN头',
  carrier       VARCHAR(64) NULL COMMENT '承运商',
  waybill_no    VARCHAR(64) NOT NULL COMMENT '运单号',
  status        VARCHAR(32) NOT NULL DEFAULT 'created' COMMENT '状态',
  track_payload JSON NULL COMMENT '轨迹载荷（回调累积）',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  UNIQUE KEY uk_waybill_no (waybill_no)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='运单';

-- 测试标准与检测（可选）
CREATE TABLE IF NOT EXISTS test_standard (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  name          VARCHAR(128) NOT NULL COMMENT '标准名称',
  version       INT NOT NULL DEFAULT 1 COMMENT '版本',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='测试标准';

CREATE TABLE IF NOT EXISTS test_attribute (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  standard_id   BIGINT NOT NULL COMMENT '标准ID',
  attr_key      VARCHAR(64) NOT NULL COMMENT '测试属性键',
  method        VARCHAR(128) NULL COMMENT '测试方法',
  unit          VARCHAR(32)  NULL COMMENT '单位',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  CONSTRAINT fk_tattr_std FOREIGN KEY (standard_id) REFERENCES test_standard(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='测试属性';

CREATE TABLE IF NOT EXISTS test_rule (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  standard_id   BIGINT NOT NULL COMMENT '标准ID',
  expr          VARCHAR(512) NOT NULL COMMENT '判定表达式（白名单函数）',
  pass_threshold VARCHAR(64) NULL COMMENT '阈值/参数',
  version       INT NOT NULL DEFAULT 1 COMMENT '版本',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  CONSTRAINT fk_trule_std FOREIGN KEY (standard_id) REFERENCES test_standard(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='测试判定规则';

SET FOREIGN_KEY_CHECKS = 1;
