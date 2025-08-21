-- HTTP 幂等键存储表（服务端去重）
CREATE TABLE IF NOT EXISTS http_idem (
  id         BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  idem_key   VARCHAR(128) NOT NULL COMMENT 'Idempotency-Key',
  endpoint   VARCHAR(128) NOT NULL COMMENT '接口标识',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  UNIQUE KEY uk_http_idem (idem_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='HTTP 幂等键表';
