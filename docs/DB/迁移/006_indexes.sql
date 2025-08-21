-- 性能优化：核心表常用查询索引
CREATE INDEX idx_sd_line_status_wh ON sd_line(status, warehouse_id);
CREATE INDEX idx_wt_status_type ON wt_task(status, type);
CREATE INDEX idx_dn_header_status_posted ON dn_header(status, posted_flag);
CREATE INDEX idx_dn_line_sku_posted ON dn_line(sku_id, posted_flag);
CREATE INDEX idx_rma_header_status_type ON rma_header(status, type);
CREATE INDEX idx_outbox_retry ON outbox(status, next_retry_at);
CREATE INDEX idx_http_idem_endpoint ON http_idem(endpoint);

