-- ============================================
-- S-9: Input Validation — DB CHECK Constraints
-- ============================================
-- เพิ่ม CHECK constraints ป้องกันค่าติดลบในตารางเงิน
-- ทำงานร่วมกับ client-side validation ใน Flutter
-- ============================================

-- pos_orders: ยอดเงินต้องไม่ติดลบ
ALTER TABLE pos_orders
  DROP CONSTRAINT IF EXISTS chk_pos_orders_subtotal_nonneg,
  ADD CONSTRAINT chk_pos_orders_subtotal_nonneg
    CHECK (subtotal >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_discount_nonneg,
  ADD CONSTRAINT chk_pos_orders_discount_nonneg
    CHECK (discount_amount >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_tax_nonneg,
  ADD CONSTRAINT chk_pos_orders_tax_nonneg
    CHECK (tax_amount >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_service_nonneg,
  ADD CONSTRAINT chk_pos_orders_service_nonneg
    CHECK (service_amount >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_net_total_nonneg,
  ADD CONSTRAINT chk_pos_orders_net_total_nonneg
    CHECK (net_total >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_paid_total_nonneg,
  ADD CONSTRAINT chk_pos_orders_paid_total_nonneg
    CHECK (paid_total >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_balance_due_nonneg,
  ADD CONSTRAINT chk_pos_orders_balance_due_nonneg
    CHECK (balance_due >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_refund_amount_nonneg,
  ADD CONSTRAINT chk_pos_orders_refund_amount_nonneg
    CHECK (refund_amount IS NULL OR refund_amount >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_loyalty_points_nonneg,
  ADD CONSTRAINT chk_pos_orders_loyalty_points_nonneg
    CHECK (loyalty_points_redeemed >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_orders_loyalty_discount_nonneg,
  ADD CONSTRAINT chk_pos_orders_loyalty_discount_nonneg
    CHECK (loyalty_discount_amount >= 0);

-- pos_order_lines: จำนวน/ราคาต้องไม่ติดลบ
ALTER TABLE pos_order_lines
  DROP CONSTRAINT IF EXISTS chk_pos_order_lines_qty_nonneg,
  ADD CONSTRAINT chk_pos_order_lines_qty_nonneg
    CHECK (quantity >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_order_lines_unit_price_nonneg,
  ADD CONSTRAINT chk_pos_order_lines_unit_price_nonneg
    CHECK (unit_price >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_order_lines_line_total_nonneg,
  ADD CONSTRAINT chk_pos_order_lines_line_total_nonneg
    CHECK (line_total >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_order_lines_discount_nonneg,
  DROP CONSTRAINT IF EXISTS chk_pos_order_lines_discount_amount_nonneg,
  ADD CONSTRAINT chk_pos_order_lines_discount_amount_nonneg
    CHECK (discount_amount IS NULL OR discount_amount >= 0);

-- pos_refunds: ยอดคืนเงินต้องไม่ติดลบ
ALTER TABLE pos_refunds
  DROP CONSTRAINT IF EXISTS chk_pos_refunds_amount_nonneg,
  ADD CONSTRAINT chk_pos_refunds_amount_nonneg
    CHECK (refund_amount >= 0);

-- pos_refund_items: จำนวนคืนต้องไม่ติดลบ
ALTER TABLE pos_refund_items
  DROP CONSTRAINT IF EXISTS chk_pos_refund_items_qty_nonneg,
  ADD CONSTRAINT chk_pos_refund_items_qty_nonneg
    CHECK (quantity >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_refund_items_amount_nonneg,
  ADD CONSTRAINT chk_pos_refund_items_amount_nonneg
    CHECK (refund_amount >= 0);

-- pos_cash_movements: ยอดเงินต้องไม่ติดลบ
ALTER TABLE pos_cash_movements
  DROP CONSTRAINT IF EXISTS chk_pos_cash_movements_amount_nonneg,
  ADD CONSTRAINT chk_pos_cash_movements_amount_nonneg
    CHECK (amount >= 0);

-- pos_payment_splits: ยอดแบ่งจ่ายต้องไม่ติดลบ
ALTER TABLE pos_payment_splits
  DROP CONSTRAINT IF EXISTS chk_pos_payment_splits_amount_nonneg,
  ADD CONSTRAINT chk_pos_payment_splits_amount_nonneg
    CHECK (amount >= 0);

-- pos_shifts: เงินสดเปิด/ปิดกะต้องไม่ติดลบ
ALTER TABLE pos_shifts
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_opening_cash_amount_nonneg,
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_closing_cash_amount_nonneg,
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_expected_cash_amount_nonneg,
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_opening_cash_nonneg,
  ADD CONSTRAINT chk_pos_shifts_opening_cash_nonneg
    CHECK (opening_cash >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_closing_cash_nonneg,
  ADD CONSTRAINT chk_pos_shifts_closing_cash_nonneg
    CHECK (closing_cash IS NULL OR closing_cash >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_expected_cash_nonneg,
  ADD CONSTRAINT chk_pos_shifts_expected_cash_nonneg
    CHECK (expected_cash IS NULL OR expected_cash >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_shifts_cash_diff_nonneg,
  ADD CONSTRAINT chk_pos_shifts_cash_diff_nonneg
    CHECK (cash_difference IS NULL OR cash_difference >= 0);

-- pos_daily_settlements: ยอดรวมต้องไม่ติดลบ
ALTER TABLE pos_daily_settlements
  DROP CONSTRAINT IF EXISTS chk_pos_daily_settlements_total_sales_nonneg,
  ADD CONSTRAINT chk_pos_daily_settlements_total_sales_nonneg
    CHECK (total_sales >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_daily_settlements_total_cash_nonneg,
  ADD CONSTRAINT chk_pos_daily_settlements_total_cash_nonneg
    CHECK (total_cash >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_daily_settlements_total_cashless_nonneg,
  ADD CONSTRAINT chk_pos_daily_settlements_total_cashless_nonneg
    CHECK (total_cashless >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_daily_settlements_total_refunds_nonneg,
  ADD CONSTRAINT chk_pos_daily_settlements_total_refunds_nonneg
    CHECK (total_refunds >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_daily_settlements_expected_cash_nonneg,
  ADD CONSTRAINT chk_pos_daily_settlements_expected_cash_nonneg
    CHECK (expected_cash >= 0),
  DROP CONSTRAINT IF EXISTS chk_pos_daily_settlements_counted_cash_nonneg,
  ADD CONSTRAINT chk_pos_daily_settlements_counted_cash_nonneg
    CHECK (counted_cash IS NULL OR counted_cash >= 0);

-- pos_order_discounts: ยอดส่วนลดต้องไม่ติดลบ
ALTER TABLE pos_order_discounts
  DROP CONSTRAINT IF EXISTS chk_pos_order_discounts_amount_nonneg,
  ADD CONSTRAINT chk_pos_order_discounts_amount_nonneg
    CHECK (discount_amount >= 0);

-- pos_loyalty_transactions: แต้มต้องไม่ติดลบ
ALTER TABLE pos_loyalty_transactions
  DROP CONSTRAINT IF EXISTS chk_pos_loyalty_transactions_points_nonneg,
  ADD CONSTRAINT chk_pos_loyalty_transactions_points_nonneg
    CHECK (points >= 0);

-- pos_held_orders: ยอดรวมต้องไม่ติดลบ
ALTER TABLE pos_held_orders
  DROP CONSTRAINT IF EXISTS chk_pos_held_orders_total_nonneg,
  DROP CONSTRAINT IF EXISTS chk_pos_held_orders_subtotal_nonneg,
  ADD CONSTRAINT chk_pos_held_orders_subtotal_nonneg
    CHECK (subtotal >= 0);

-- ============================================
-- End of S-9 Migration
-- ============================================
