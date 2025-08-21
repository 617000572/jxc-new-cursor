-- 库存相关存储过程与幂等等支持（MySQL）
SET NAMES utf8mb4;

-- 幂等插入预留：若 reserved_key 已存在则返回，不重复插入
DROP PROCEDURE IF EXISTS sp_reservation_create;
CREATE PROCEDURE sp_reservation_create(
  IN p_reserved_key VARCHAR(128),
  IN p_warehouse_id BIGINT,
  IN p_sku_id BIGINT,
  IN p_batch_id VARCHAR(64),
  IN p_lpn VARCHAR(64),
  IN p_qty DECIMAL(20,6),
  IN p_ref_doc VARCHAR(64)
)
sp_reservation_create_label: BEGIN
  DECLARE v_exists INT DEFAULT 0;
  SELECT COUNT(1) INTO v_exists FROM reservation WHERE reserved_key = p_reserved_key;
  IF v_exists > 0 THEN
    SELECT 'OK' AS code, 'EXISTS' AS message;
    LEAVE sp_reservation_create_label;
  END IF;
  INSERT INTO reservation(reserved_key, warehouse_id, sku_id, batch_id, lpn, qty, ref_doc, created_at, updated_at)
  VALUES(p_reserved_key, p_warehouse_id, p_sku_id, NULLIF(p_batch_id,''), NULLIF(p_lpn,''), p_qty, p_ref_doc, NOW(), NOW());
  SELECT 'OK' AS code, 'CREATED' AS message;
END sp_reservation_create_label;

-- 扣减库存（指定唯一维度），带乐观锁与幂等等示例
-- 要求：传入 idempotency key，外层保证在事务中调用
DROP PROCEDURE IF EXISTS sp_inventory_deduct;
CREATE PROCEDURE sp_inventory_deduct(
  IN p_idem_key VARCHAR(128),
  IN p_warehouse_id BIGINT,
  IN p_bin_id BIGINT,
  IN p_sku_id BIGINT,
  IN p_batch_id VARCHAR(64),
  IN p_serial_no VARCHAR(128),
  IN p_lpn VARCHAR(64),
  IN p_qty DECIMAL(20,6),
  IN p_ref_doc VARCHAR(64),
  IN p_ref_line VARCHAR(64)
)
sp_inventory_deduct_label: BEGIN
  DECLARE v_exists INT DEFAULT 0;
  DECLARE v_id BIGINT;
  DECLARE v_ver BIGINT;
  SELECT COUNT(1) INTO v_exists FROM inventory_ledger WHERE ref_doc=p_ref_doc AND ref_line=p_ref_line;
  IF v_exists > 0 THEN
    SELECT 'OK' AS code, 'LEDGER_EXISTS' AS message;
    LEAVE sp_inventory_deduct_label;
  END IF;
  SELECT id, version INTO v_id, v_ver FROM inventory
    WHERE warehouse_id = p_warehouse_id AND bin_id = p_bin_id AND sku_id = p_sku_id
      AND IFNULL(batch_id,'') = IFNULL(NULLIF(p_batch_id,''),'')
      AND IFNULL(serial_no,'') = IFNULL(NULLIF(p_serial_no,''),'')
      AND IFNULL(lpn,'') = IFNULL(NULLIF(p_lpn,''),'')
    FOR UPDATE;
  IF v_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='库存记录不存在';
  END IF;
  UPDATE inventory
    SET qty_physical = qty_physical - p_qty,
        qty_reserved = IF(qty_reserved >= p_qty, qty_reserved - p_qty, qty_reserved),
        version = version + 1,
        updated_at = NOW()
    WHERE id = v_id AND version = v_ver;
  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '40001' SET MESSAGE_TEXT='并发冲突，请重试';
  END IF;
  INSERT INTO inventory_ledger(sku_id, warehouse_id, bin_id, batch_id, lpn, qty_delta, cost_delta, ref_doc, ref_line, created_at)
  VALUES(p_sku_id, p_warehouse_id, p_bin_id, NULLIF(p_batch_id,''), NULLIF(p_lpn,''), -p_qty, NULL, p_ref_doc, p_ref_line, NOW());
  SELECT 'OK' AS code, 'DEDUCTED' AS message;
END sp_inventory_deduct_label;
