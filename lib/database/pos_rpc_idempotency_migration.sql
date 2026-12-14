-- ============================================================================
-- POS S-3/S-4: RPC Money Transactions + Idempotency Keys
-- ============================================================================
-- S-3: ธุรกรรมเงินทั้งหมดต้องผ่าน SECURITY DEFINER RPC (atomic transaction)
--      ถอนสิทธิ์ INSERT/UPDATE/DELETE ตรงจาก client บนตารางเงิน
-- S-4: Idempotency key กัน double-submit (กดจ่ายซ้ำ / offline replay)
-- ============================================================================
-- ลำดับการรัน: ต้องรันหลัง pos_security_rls_migration.sql และ pos_cash_movements_migration.sql
-- ============================================================================

-- ============================================================================
-- 1. ตาราง Idempotency Keys
-- ============================================================================

CREATE TABLE IF NOT EXISTS pos_idempotency_keys (
    idempotency_key TEXT PRIMARY KEY,
    operation TEXT NOT NULL,           -- 'create_pos_order' | 'refund_pos_order' | 'record_cash_movement' | 'save_payment_splits'
    result JSONB,                      -- ผลลัพธ์ที่เก็บไว้สำหรับ replay
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pos_idempotency_keys_operation ON pos_idempotency_keys(operation);

ALTER TABLE pos_idempotency_keys ENABLE ROW LEVEL SECURITY;

-- อ่านได้ (ตรวจสอบสถานะ) แต่เขียนผ่าน RPC เท่านั้น — ไม่มี INSERT/UPDATE/DELETE policy
DROP POLICY IF EXISTS "rpc_read_idempotency" ON pos_idempotency_keys;
CREATE POLICY "rpc_read_idempotency" ON pos_idempotency_keys FOR SELECT TO authenticated USING (true);

COMMENT ON TABLE pos_idempotency_keys IS 'Idempotency key สำหรับธุรกรรมเงิน (S-4) — ป้องกัน double-submit';
COMMENT ON COLUMN pos_idempotency_keys.operation IS 'ประเภทธุรกรรมที่ใช้ key นี้';

-- ============================================================================
-- 2. RPC: create_pos_order — สร้างบิลแบบ atomic ครบวงจร
-- ============================================================================
-- ครอบ: validate สต็อก → insert order → insert lines → ตัดสต็อก → adjustments
--       → attach โต๊ะ → order discounts → loyalty earn → status log
-- ============================================================================

CREATE OR REPLACE FUNCTION create_pos_order(
    p_idempotency_key TEXT,
    p_cart_items JSONB,
    p_subtotal DOUBLE PRECISION,
    p_discount_amount DOUBLE PRECISION,
    p_discount_note TEXT,
    p_tax_rate DOUBLE PRECISION,
    p_tax_amount DOUBLE PRECISION,
    p_service_rate DOUBLE PRECISION,
    p_service_amount DOUBLE PRECISION,
    p_net_total DOUBLE PRECISION,
    p_payment_method TEXT,
    p_responsible_user_id UUID,
    p_responsible_user_name TEXT,
    p_cashier_user_id UUID DEFAULT NULL,
    p_cashier_user_name TEXT DEFAULT NULL,
    p_order_type TEXT DEFAULT 'walk_in',
    p_table_number TEXT DEFAULT NULL,
    p_table_id UUID DEFAULT NULL,
    p_table_session_id UUID DEFAULT NULL,
    p_customer_user_id UUID DEFAULT NULL,
    p_customer_name TEXT DEFAULT NULL,
    p_user_name TEXT DEFAULT NULL,
    p_applied_discounts JSONB DEFAULT '[]'::JSONB,
    p_total_discount_amount DOUBLE PRECISION DEFAULT 0,
    p_customer_id UUID DEFAULT NULL,
    p_loyalty_points_redeemed DOUBLE PRECISION DEFAULT 0,
    p_loyalty_discount_amount DOUBLE PRECISION DEFAULT 0,
    p_shift_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_claim TEXT;
    v_existing JSONB;
    v_item JSONB;
    v_product_id UUID;
    v_qty DOUBLE PRECISION;
    v_unit_price DOUBLE PRECISION;
    v_line_total DOUBLE PRECISION;
    v_item_discount DOUBLE PRECISION;
    v_current_qty DOUBLE PRECISION;
    v_reserved_qty DOUBLE PRECISION;
    v_new_qty DOUBLE PRECISION;
    v_order_id UUID;
    v_order_number TEXT;
    v_combined_discount DOUBLE PRECISION;
    v_user_id UUID;
    v_discount JSONB;
    v_program_id UUID;
    v_points_per_baht DOUBLE PRECISION;
    v_expiry_days INT;
    v_earned_points DOUBLE PRECISION;
    v_wallet_id UUID;
    v_current_total DOUBLE PRECISION;
    v_current_available DOUBLE PRECISION;
    v_expires_at TIMESTAMPTZ;
BEGIN
    -- ============ S-4: Claim idempotency key ก่อนทำงาน ============
    INSERT INTO pos_idempotency_keys (idempotency_key, operation, result)
    VALUES (p_idempotency_key, 'create_pos_order', NULL)
    ON CONFLICT (idempotency_key) DO NOTHING
    RETURNING idempotency_key INTO v_claim;

    IF v_claim IS NULL THEN
        -- key ซ้ำ → คืนผลลัพธ์เดิม (replay) หรือ error ถ้า operation ไม่ตรง
        SELECT result INTO v_existing FROM pos_idempotency_keys
        WHERE idempotency_key = p_idempotency_key;
        IF v_existing IS NOT NULL THEN
            RETURN v_existing;
        END IF;
        RAISE EXCEPTION 'Idempotency key ซ้ำ: %', p_idempotency_key;
    END IF;

    v_user_id := auth.uid();
    v_combined_discount := COALESCE(p_discount_amount, 0) + COALESCE(p_total_discount_amount, 0) + COALESCE(p_loyalty_discount_amount, 0);

    -- ============ Step 1: Validate สต็อกทุกรายการ + ล็อกแถวกัน oversell ============
    IF jsonb_array_length(COALESCE(p_cart_items, '[]'::JSONB)) = 0 THEN
        RAISE EXCEPTION 'ตะกร้าสินค้าว่าง';
    END IF;

    FOR v_item IN SELECT jsonb_array_elements(p_cart_items)
    LOOP
        v_product_id := (v_item->>'product_id')::UUID;
        v_qty := (v_item->>'quantity')::DOUBLE PRECISION;

        SELECT quantity, COALESCE(reserved_quantity, 0)
        INTO v_current_qty, v_reserved_qty
        FROM inventory_products
        WHERE id = v_product_id
        FOR UPDATE;

        IF v_current_qty IS NULL THEN
            RAISE EXCEPTION 'ไม่พบสินค้า ID: %', v_product_id;
        END IF;

        IF (v_current_qty - v_reserved_qty) < v_qty THEN
            RAISE EXCEPTION 'สต็อกไม่พอสำหรับสินค้า % (มี % ต้องการ %)',
                v_product_id, (v_current_qty - v_reserved_qty), v_qty;
        END IF;
    END LOOP;

    -- ============ Step 2: สร้าง order header ============
    INSERT INTO pos_orders (
        order_number, user_id, user_name, order_type,
        table_number, table_id, table_session_id,
        responsible_user_id, responsible_user_name,
        cashier_user_id, cashier_user_name,
        customer_user_id, customer_name,
        subtotal, discount_amount, discount_note,
        tax_rate, tax_amount, service_rate, service_amount,
        net_total, paid_total, balance_due,
        payment_method, status,
        loyalty_points_redeemed, loyalty_discount_amount,
        customer_id, shift_id
    ) VALUES (
        '', v_user_id, COALESCE(p_user_name, 'พนักงาน'), p_order_type,
        p_table_number, p_table_id, p_table_session_id,
        p_responsible_user_id, p_responsible_user_name,
        p_cashier_user_id, p_cashier_user_name,
        p_customer_user_id, p_customer_name,
        p_subtotal, v_combined_discount, p_discount_note,
        p_tax_rate, p_tax_amount, p_service_rate, p_service_amount,
        p_net_total, p_net_total, 0,
        p_payment_method, 'completed',
        COALESCE(p_loyalty_points_redeemed, 0), COALESCE(p_loyalty_discount_amount, 0),
        p_customer_id, p_shift_id
    )
    RETURNING id, order_number INTO v_order_id, v_order_number;

    -- ============ Step 3: Insert order lines + ตัดสต็อก + adjustments ============
    FOR v_item IN SELECT jsonb_array_elements(p_cart_items)
    LOOP
        v_product_id := (v_item->>'product_id')::UUID;
        v_qty := (v_item->>'quantity')::DOUBLE PRECISION;
        v_unit_price := (v_item->>'unit_price')::DOUBLE PRECISION;
        v_line_total := (v_item->>'line_total')::DOUBLE PRECISION;
        v_item_discount := COALESCE((v_item->>'item_discount')::DOUBLE PRECISION, 0);

        INSERT INTO pos_order_lines (
            order_id, product_id, product_name, unit_name,
            quantity, unit_price, line_total,
            tax_exempt, tax_rate, note,
            discount_amount, final_line_total
        ) VALUES (
            v_order_id, v_product_id, v_item->>'product_name', v_item->>'unit_name',
            v_qty, v_unit_price, v_line_total,
            COALESCE((v_item->>'tax_exempt')::BOOLEAN, false), COALESCE((v_item->>'tax_rate')::DOUBLE PRECISION, 0),
            COALESCE(v_item->>'note', ''),
            v_item_discount, v_line_total - v_item_discount
        );

        SELECT quantity INTO v_current_qty
        FROM inventory_products
        WHERE id = v_product_id
        FOR UPDATE;

        v_new_qty := v_current_qty - v_qty;
        UPDATE inventory_products
        SET quantity = v_new_qty, updated_at = now()
        WHERE id = v_product_id;

        INSERT INTO inventory_adjustments (
            product_id, type, quantity_before, quantity_after, quantity_change,
            reason, reference_id, user_name, status
        ) VALUES (
            v_product_id, 'sale', v_current_qty, v_new_qty, -v_qty,
            'ขาย POS (' || v_order_number || ')', v_order_id, COALESCE(p_user_name, 'พนักงาน'), 'completed'
        );
    END LOOP;

    -- ============ Step 4: Attach โต๊ะ (dine-in) ============
    IF p_table_id IS NOT NULL AND p_table_session_id IS NOT NULL THEN
        UPDATE restaurant_table_sessions
        SET current_order_id = v_order_id, status = 'open'
        WHERE id = p_table_session_id AND table_id = p_table_id;

        UPDATE restaurant_tables
        SET current_order_id = v_order_id, current_session_id = p_table_session_id,
            status = 'occupied', updated_at = now()
        WHERE id = p_table_id;
    END IF;

    -- ============ Step 5: บันทึก order discounts ============
    FOR v_discount IN SELECT jsonb_array_elements(COALESCE(p_applied_discounts, '[]'::JSONB))
    LOOP
        INSERT INTO pos_order_discounts (
            order_id, discount_id, promotion_id,
            discount_name, discount_type, discount_value, discount_amount,
            applied_by
        ) VALUES (
            v_order_id,
            NULLIF(v_discount->>'discount_id', '')::UUID,
            NULLIF(v_discount->>'promotion_id', '')::UUID,
            COALESCE(v_discount->>'discount_name', 'ส่วนลด'),
            COALESCE(v_discount->>'discount_type', 'fixed'),
            COALESCE((v_discount->>'discount_value')::DOUBLE PRECISION, 0),
            COALESCE((v_discount->>'discount_amount')::DOUBLE PRECISION, 0),
            v_user_id
        );
    END LOOP;

    -- ============ Step 6: สะสม Loyalty Points ============
    IF p_customer_id IS NOT NULL THEN
        SELECT id, points_per_baht, points_expiry_days
        INTO v_program_id, v_points_per_baht, v_expiry_days
        FROM pos_loyalty_programs
        WHERE is_active = true
        LIMIT 1;

        IF v_program_id IS NOT NULL THEN
            v_earned_points := p_net_total * COALESCE(v_points_per_baht, 1);

            IF v_earned_points > 0 THEN
                SELECT id, total_points, available_points
                INTO v_wallet_id, v_current_total, v_current_available
                FROM pos_customer_loyalty_wallets
                WHERE customer_id = p_customer_id AND loyalty_program_id = v_program_id
                FOR UPDATE;

                IF v_wallet_id IS NULL THEN
                    INSERT INTO pos_customer_loyalty_wallets (
                        customer_id, loyalty_program_id, total_points, redeemed_points, available_points
                    ) VALUES (
                        p_customer_id, v_program_id, 0, 0, 0
                    )
                    RETURNING id INTO v_wallet_id;
                    v_current_total := 0;
                    v_current_available := 0;
                END IF;

                v_expires_at := CASE
                    WHEN v_expiry_days IS NOT NULL THEN now() + (v_expiry_days || ' days')::INTERVAL
                    ELSE NULL
                END;

                INSERT INTO pos_loyalty_transactions (
                    wallet_id, order_id, transaction_type, points,
                    balance_after, reason, expires_at, created_by
                ) VALUES (
                    v_wallet_id, v_order_id, 'earn', v_earned_points,
                    v_current_available + v_earned_points,
                    'สะสมแต้มจากบิล ' || v_order_number, v_expires_at, v_user_id
                );

                UPDATE pos_customer_loyalty_wallets
                SET total_points = v_current_total + v_earned_points,
                    available_points = v_current_available + v_earned_points,
                    last_transaction_at = now(), updated_at = now()
                WHERE id = v_wallet_id;

                UPDATE pos_orders SET loyalty_points_earned = v_earned_points
                WHERE id = v_order_id;
            END IF;
        END IF;
    END IF;

    -- ============ Step 7: บันทึก status log ============
    INSERT INTO pos_order_status_log (
        order_id, from_status, to_status, changed_by, changed_by_name, reason
    ) VALUES (
        v_order_id, NULL, 'completed', v_user_id, COALESCE(p_user_name, 'พนักงาน'),
        'ชำระเงินด้วย ' || p_payment_method
    );

    -- ============ Step 8: บันทึกผลลัพธ์ลง idempotency key ============
    UPDATE pos_idempotency_keys
    SET result = jsonb_build_object(
        'id', v_order_id,
        'order_number', v_order_number,
        'net_total', p_net_total,
        'payment_method', p_payment_method,
        'is_offline', false
    )
    WHERE idempotency_key = p_idempotency_key;

    RETURN jsonb_build_object(
        'id', v_order_id,
        'order_number', v_order_number,
        'net_total', p_net_total,
        'payment_method', p_payment_method,
        'is_offline', false
    );
END;
$$;

-- ============================================================================
-- 3. RPC: refund_pos_order — void / full / partial แบบ atomic
-- ============================================================================

CREATE OR REPLACE FUNCTION refund_pos_order(
    p_idempotency_key TEXT,
    p_order_id UUID,
    p_refund_type TEXT,
    p_refund_amount DOUBLE PRECISION,
    p_refund_method TEXT DEFAULT NULL,
    p_reason TEXT DEFAULT NULL,
    p_user_id UUID DEFAULT NULL,
    p_user_name TEXT DEFAULT NULL,
    p_approved_by_user_id UUID DEFAULT NULL,
    p_approved_by_name TEXT DEFAULT NULL,
    p_refund_lines JSONB DEFAULT '[]'::JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_claim TEXT;
    v_existing JSONB;
    v_refund_id UUID;
    v_order RECORD;
    v_existing_refund DOUBLE PRECISION;
    v_line RECORD;
    v_product_id UUID;
    v_qty DOUBLE PRECISION;
    v_current_qty DOUBLE PRECISION;
    v_new_qty DOUBLE PRECISION;
    v_to_status TEXT;
BEGIN
    -- ============ S-4: Claim idempotency key ============
    INSERT INTO pos_idempotency_keys (idempotency_key, operation, result)
    VALUES (p_idempotency_key, 'refund_pos_order', NULL)
    ON CONFLICT (idempotency_key) DO NOTHING
    RETURNING idempotency_key INTO v_claim;

    IF v_claim IS NULL THEN
        SELECT result INTO v_existing FROM pos_idempotency_keys
        WHERE idempotency_key = p_idempotency_key;
        IF v_existing IS NOT NULL THEN
            RETURN v_existing;
        END IF;
        RAISE EXCEPTION 'Idempotency key ซ้ำ: %', p_idempotency_key;
    END IF;

    IF p_refund_type NOT IN ('void', 'full', 'partial') THEN
        RAISE EXCEPTION 'refund_type ต้องเป็น void/full/partial เท่านั้น';
    END IF;

    IF p_refund_amount <= 0 THEN
        RAISE EXCEPTION 'refund_amount ต้องมากกว่า 0';
    END IF;

    -- ล็อก order เพื่อกัน refund ซ้ำซ้อน
    SELECT * INTO v_order FROM pos_orders WHERE id = p_order_id FOR UPDATE;
    IF v_order.id IS NULL THEN
        RAISE EXCEPTION 'ไม่พบออเดอร์: %', p_order_id;
    END IF;

    -- ============ Step 1: สร้าง refund ============
    INSERT INTO pos_refunds (
        order_id, refund_type, refund_amount, refund_method, reason,
        approved_by, approved_by_name, refunded_by, refunded_by_name,
        status, refunded_at
    ) VALUES (
        p_order_id, p_refund_type, p_refund_amount, p_refund_method, p_reason,
        COALESCE(p_approved_by_user_id, p_user_id), COALESCE(p_approved_by_name, p_user_name),
        p_user_id, p_user_name, 'completed', now()
    )
    RETURNING id INTO v_refund_id;

    -- ============ Step 2: อัปเดตสถานะบิล ============
    IF p_refund_type = 'partial' THEN
        SELECT COALESCE(refund_amount, 0) INTO v_existing_refund FROM pos_orders WHERE id = p_order_id;
        UPDATE pos_orders
        SET refund_amount = v_existing_refund + p_refund_amount,
            refund_status = 'partial_refund'
        WHERE id = p_order_id;
        v_to_status := 'partial_refund';
    ELSIF p_refund_type = 'void' THEN
        UPDATE pos_orders
        SET status = 'voided', refund_amount = p_refund_amount, refund_status = 'voided'
        WHERE id = p_order_id;
        v_to_status := 'voided';
    ELSE
        UPDATE pos_orders
        SET status = 'refunded', refund_amount = p_refund_amount, refund_status = 'refunded'
        WHERE id = p_order_id;
        v_to_status := 'refunded';
    END IF;

    -- ============ Step 3: บันทึก refund items (เฉพาะ partial) ============
    IF p_refund_type = 'partial' THEN
        INSERT INTO pos_refund_items (refund_id, order_line_id, quantity, refund_amount)
        SELECT v_refund_id,
               (line->>'order_line_id')::UUID,
               (line->>'quantity')::INT,
               (line->>'refund_amount')::DOUBLE PRECISION
        FROM jsonb_array_elements(p_refund_lines) AS line;
    END IF;

    -- ============ Step 4: บันทึก status log ============
    INSERT INTO pos_order_status_log (
        order_id, from_status, to_status, changed_by, changed_by_name, reason
    ) VALUES (
        p_order_id, v_order.status, v_to_status, p_user_id, p_user_name,
        COALESCE(p_reason, '')
    );

    -- ============ Step 5: คืนสต็อก ============
    IF p_refund_type = 'partial' THEN
        FOR v_line IN
            SELECT (line->>'order_line_id')::UUID AS order_line_id,
                   (line->>'quantity')::DOUBLE PRECISION AS qty
            FROM jsonb_array_elements(p_refund_lines) AS line
        LOOP
            SELECT product_id INTO v_product_id FROM pos_order_lines WHERE id = v_line.order_line_id;
            IF v_product_id IS NOT NULL AND v_line.qty > 0 THEN
                SELECT quantity INTO v_current_qty FROM inventory_products WHERE id = v_product_id FOR UPDATE;
                v_new_qty := v_current_qty + v_line.qty;
                UPDATE inventory_products SET quantity = v_new_qty, updated_at = now() WHERE id = v_product_id;
                INSERT INTO inventory_adjustments (
                    product_id, type, quantity_before, quantity_after, quantity_change,
                    reason, reference_id, user_name, status
                ) VALUES (
                    v_product_id, 'void_return', v_current_qty, v_new_qty, v_line.qty,
                    'คืน stock บางรายการจาก order', v_line.order_line_id, p_user_name, 'completed'
                );
            END IF;
        END LOOP;
    ELSE
        FOR v_line IN SELECT product_id, quantity FROM pos_order_lines WHERE order_id = p_order_id
        LOOP
            IF v_line.product_id IS NOT NULL AND v_line.quantity > 0 THEN
                SELECT quantity INTO v_current_qty FROM inventory_products WHERE id = v_line.product_id FOR UPDATE;
                v_new_qty := v_current_qty + v_line.quantity;
                UPDATE inventory_products SET quantity = v_new_qty, updated_at = now() WHERE id = v_line.product_id;
                INSERT INTO inventory_adjustments (
                    product_id, type, quantity_before, quantity_after, quantity_change,
                    reason, reference_id, user_name, status
                ) VALUES (
                    v_line.product_id, 'void_return', v_current_qty, v_new_qty, v_line.quantity,
                    'คืน stock จาก Void/Refund order ' || p_order_id, p_order_id, p_user_name, 'completed'
                );
            END IF;
        END LOOP;

        -- คืนสถานะโต๊ะสำหรับ dine-in
        IF v_order.order_type = 'dine_in' AND v_order.table_id IS NOT NULL THEN
            UPDATE restaurant_tables
            SET status = 'available', current_order_id = NULL, updated_at = now()
            WHERE id = v_order.table_id;
        END IF;
    END IF;

    -- ============ Step 6: บันทึกผลลัพธ์ ============
    UPDATE pos_idempotency_keys
    SET result = jsonb_build_object(
        'id', v_refund_id,
        'order_id', p_order_id,
        'refund_type', p_refund_type,
        'refund_amount', p_refund_amount
    )
    WHERE idempotency_key = p_idempotency_key;

    RETURN jsonb_build_object(
        'id', v_refund_id,
        'order_id', p_order_id,
        'refund_type', p_refund_type,
        'refund_amount', p_refund_amount
    );
END;
$$;

-- ============================================================================
-- 4. RPC: record_cash_movement — เบิก/ฝาก/นำเงินออกระหว่างกะ
-- ============================================================================

CREATE OR REPLACE FUNCTION record_cash_movement(
    p_idempotency_key TEXT,
    p_shift_id UUID,
    p_movement_type TEXT,
    p_amount DOUBLE PRECISION,
    p_reason TEXT,
    p_user_id UUID DEFAULT NULL,
    p_user_name TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_claim TEXT;
    v_existing JSONB;
    v_movement_id UUID;
BEGIN
    INSERT INTO pos_idempotency_keys (idempotency_key, operation, result)
    VALUES (p_idempotency_key, 'record_cash_movement', NULL)
    ON CONFLICT (idempotency_key) DO NOTHING
    RETURNING idempotency_key INTO v_claim;

    IF v_claim IS NULL THEN
        SELECT result INTO v_existing FROM pos_idempotency_keys
        WHERE idempotency_key = p_idempotency_key;
        IF v_existing IS NOT NULL THEN
            RETURN v_existing;
        END IF;
        RAISE EXCEPTION 'Idempotency key ซ้ำ: %', p_idempotency_key;
    END IF;

    IF p_movement_type NOT IN ('paid_in', 'paid_out', 'drop') THEN
        RAISE EXCEPTION 'movement_type ต้องเป็น paid_in/paid_out/drop เท่านั้น';
    END IF;

    IF p_amount <= 0 THEN
        RAISE EXCEPTION 'amount ต้องมากกว่า 0';
    END IF;

    INSERT INTO pos_cash_movements (
        shift_id, movement_type, amount, reason, performed_by, performed_by_name
    ) VALUES (
        p_shift_id, p_movement_type, p_amount, p_reason, p_user_id, p_user_name
    )
    RETURNING id INTO v_movement_id;

    UPDATE pos_idempotency_keys
    SET result = jsonb_build_object(
        'id', v_movement_id,
        'shift_id', p_shift_id,
        'movement_type', p_movement_type,
        'amount', p_amount
    )
    WHERE idempotency_key = p_idempotency_key;

    RETURN jsonb_build_object(
        'id', v_movement_id,
        'shift_id', p_shift_id,
        'movement_type', p_movement_type,
        'amount', p_amount
    );
END;
$$;

-- ============================================================================
-- 5. RPC: save_payment_splits — บันทึกการแบ่งชำระ
-- ============================================================================

CREATE OR REPLACE FUNCTION save_payment_splits(
    p_idempotency_key TEXT,
    p_order_id UUID,
    p_splits JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_claim TEXT;
    v_existing JSONB;
    v_split JSONB;
    v_count INT := 0;
BEGIN
    INSERT INTO pos_idempotency_keys (idempotency_key, operation, result)
    VALUES (p_idempotency_key, 'save_payment_splits', NULL)
    ON CONFLICT (idempotency_key) DO NOTHING
    RETURNING idempotency_key INTO v_claim;

    IF v_claim IS NULL THEN
        SELECT result INTO v_existing FROM pos_idempotency_keys
        WHERE idempotency_key = p_idempotency_key;
        IF v_existing IS NOT NULL THEN
            RETURN v_existing;
        END IF;
        RAISE EXCEPTION 'Idempotency key ซ้ำ: %', p_idempotency_key;
    END IF;

    IF jsonb_array_length(COALESCE(p_splits, '[]'::JSONB)) = 0 THEN
        RAISE EXCEPTION 'ไม่มีรายการแบ่งชำระ';
    END IF;

    FOR v_split IN SELECT jsonb_array_elements(p_splits)
    LOOP
        INSERT INTO pos_payment_splits (
            order_id, payment_method, amount, reference_number, note, paid_at
        ) VALUES (
            p_order_id,
            v_split->>'payment_method',
            (v_split->>'amount')::DOUBLE PRECISION,
            v_split->>'reference_number',
            v_split->>'note',
            COALESCE((v_split->>'paid_at')::TIMESTAMPTZ, now())
        );
        v_count := v_count + 1;
    END LOOP;

    UPDATE pos_idempotency_keys
    SET result = jsonb_build_object('order_id', p_order_id, 'saved_count', v_count)
    WHERE idempotency_key = p_idempotency_key;

    RETURN jsonb_build_object('order_id', p_order_id, 'saved_count', v_count);
END;
$$;

-- ============================================================================
-- 6. ถอนสิทธิ์ write ตรงจาก client บนตารางเงิน (S-3)
-- ============================================================================
-- ลบ policy เดิมทั้งหมดบนตารางเงิน แล้วสร้าง SELECT-only
-- เขียนได้ผ่าน RPC (SECURITY DEFINER) เท่านั้น

DO $$
DECLARE pol RECORD;
BEGIN
    FOR pol IN
        SELECT policyname, tablename
        FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename IN (
            'pos_orders', 'pos_order_lines',
            'pos_refunds', 'pos_refund_items',
            'pos_payment_splits', 'pos_cash_movements'
          )
    LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON %I', pol.policyname, pol.tablename);
    END LOOP;
END $$;

ALTER TABLE IF EXISTS pos_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS pos_order_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS pos_refunds ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS pos_refund_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS pos_payment_splits ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS pos_cash_movements ENABLE ROW LEVEL SECURITY;

-- SELECT-only policies (อ่านได้ทุกคน authenticated, เขียนผ่าน RPC เท่านั้น)
DROP POLICY IF EXISTS "rpc_read_orders" ON pos_orders;
CREATE POLICY "rpc_read_orders" ON pos_orders FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "rpc_read_order_lines" ON pos_order_lines;
CREATE POLICY "rpc_read_order_lines" ON pos_order_lines FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "rpc_read_refunds" ON pos_refunds;
CREATE POLICY "rpc_read_refunds" ON pos_refunds FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "rpc_read_refund_items" ON pos_refund_items;
CREATE POLICY "rpc_read_refund_items" ON pos_refund_items FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "rpc_read_payment_splits" ON pos_payment_splits;
CREATE POLICY "rpc_read_payment_splits" ON pos_payment_splits FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "rpc_read_cash_movements" ON pos_cash_movements;
CREATE POLICY "rpc_read_cash_movements" ON pos_cash_movements FOR SELECT TO authenticated USING (true);

-- ============================================================================
-- 7. Grant execute ให้ authenticated
-- ============================================================================

GRANT EXECUTE ON FUNCTION create_pos_order(
    TEXT, JSONB, DOUBLE PRECISION, DOUBLE PRECISION, TEXT, DOUBLE PRECISION, DOUBLE PRECISION,
    DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, TEXT, UUID, TEXT, UUID, TEXT, TEXT,
    TEXT, UUID, UUID, UUID, TEXT, TEXT, JSONB, DOUBLE PRECISION, UUID, DOUBLE PRECISION,
    DOUBLE PRECISION, UUID
) TO authenticated;

GRANT EXECUTE ON FUNCTION refund_pos_order(
    TEXT, UUID, TEXT, DOUBLE PRECISION, TEXT, TEXT, UUID, TEXT, UUID, TEXT, JSONB
) TO authenticated;

GRANT EXECUTE ON FUNCTION record_cash_movement(
    TEXT, UUID, TEXT, DOUBLE PRECISION, TEXT, UUID, TEXT
) TO authenticated;

GRANT EXECUTE ON FUNCTION save_payment_splits(
    TEXT, UUID, JSONB
) TO authenticated;

-- ============================================================================
-- CHECKLIST / สถานะงาน
-- ============================================================================
-- [x] S-3: RPC create_pos_order / refund_pos_order / record_cash_movement / save_payment_splits
-- [x] S-3: Revoke INSERT/UPDATE/DELETE บนตารางเงิน (SELECT-only)
-- [x] S-4: pos_idempotency_keys + claim-first pattern กัน double-submit
-- [ ] รัน migration นี้ใน Supabase
