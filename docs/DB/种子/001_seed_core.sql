-- 核心种子数据（可幂等执行）
SET NAMES utf8mb4;

-- 计量单位
INSERT INTO uom (code, name) VALUES
  ('PCS','件'),
  ('BOX','箱'),
  ('KG','千克')
ON DUPLICATE KEY UPDATE name=VALUES(name);

-- 仓库与库位
INSERT INTO warehouse (code, name) VALUES ('WH1','一号仓')
ON DUPLICATE KEY UPDATE name=VALUES(name);

INSERT INTO bin (warehouse_id, code, type, quality_zone)
SELECT w.id, 'A-01', 'pick', 'qualified' FROM warehouse w WHERE w.code='WH1'
ON DUPLICATE KEY UPDATE type=VALUES(type), quality_zone=VALUES(quality_zone);

-- 物料
INSERT INTO material (sku_code, name, category, brand, default_uom_id, status, description)
SELECT 'SKU001','样例商品-手机','电子','BrandX', u.id, 1, '演示用样例' FROM uom u WHERE u.code='PCS'
ON DUPLICATE KEY UPDATE name=VALUES(name), category=VALUES(category), brand=VALUES(brand), default_uom_id=VALUES(default_uom_id), status=VALUES(status), description=VALUES(description);

-- 条码
INSERT INTO barcode (material_id, code, type)
SELECT m.id, '6900000000001', 'EAN' FROM material m WHERE m.sku_code='SKU001'
ON DUPLICATE KEY UPDATE type=VALUES(type);

-- 伙伴（客户/供应商）
INSERT INTO partner (partner_code, name, type, status)
VALUES ('CUST001','示例客户','customer',1)
ON DUPLICATE KEY UPDATE name=VALUES(name), type=VALUES(type), status=VALUES(status);

INSERT INTO partner (partner_code, name, type, status)
VALUES ('SUP001','示例供应商','supplier',1)
ON DUPLICATE KEY UPDATE name=VALUES(name), type=VALUES(type), status=VALUES(status);

-- 税档
INSERT INTO tax_profile (name, rate, mode)
VALUES ('默认税档', 13.0000, 'exclusive')
ON DUPLICATE KEY UPDATE rate=VALUES(rate), mode=VALUES(mode);

-- 价目表
INSERT INTO price_list (name, scope, currency)
VALUES ('标准价目表','默认','CNY')
ON DUPLICATE KEY UPDATE scope=VALUES(scope), currency=VALUES(currency);

INSERT INTO price_item (price_list_id, material_id, tier_min_qty, price, currency)
SELECT pl.id, m.id, 1, 1999.00, 'CNY'
FROM price_list pl, material m
WHERE pl.name='标准价目表' AND m.sku_code='SKU001'
ON DUPLICATE KEY UPDATE price=VALUES(price), currency=VALUES(currency);
