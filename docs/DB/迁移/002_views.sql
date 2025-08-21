-- 视图：库存可用量与物理/预留合并展示
DROP VIEW IF EXISTS v_inventory_overview;
CREATE VIEW v_inventory_overview AS
SELECT 
  i.warehouse_id        AS 仓库ID,
  i.bin_id              AS 库位ID,
  i.sku_id              AS SKU_ID,
  i.batch_id            AS 批次号,
  i.lpn                 AS LPN,
  i.quality_status      AS 质量状态,
  i.qty_physical        AS 物理数量,
  i.qty_reserved        AS 预留数量,
  (i.qty_physical - i.qty_reserved) AS 可用数量,
  i.expiry_date         AS 有效期,
  i.updated_at          AS 更新时间
FROM inventory i;
