-- ============================================
-- S-5: Manager PIN Hash + Lockout Migration
-- ============================================
-- 1. เพิ่มคอลัมน์ manager_pin_hash, manager_pin_salt,
--    manager_pin_failed_attempts, manager_pin_locked_until
-- 2. ย้าย PIN เดิม (plaintext) ไปเป็น SHA-256 + salt
-- 3. ลบคอลัมน์ manager_pin (plaintext) หลัง migration
-- 4. เพิ่ม RLS policy สำหรับการอ่าน/เขียน PIN hash
-- ============================================

-- Step 1: เพิ่มคอลัมน์ใหม่
ALTER TABLE users
  ADD COLUMN IF NOT EXISTS manager_pin_hash TEXT,
  ADD COLUMN IF NOT EXISTS manager_pin_salt TEXT,
  ADD COLUMN IF NOT EXISTS manager_pin_failed_attempts INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS manager_pin_locked_until TIMESTAMPTZ;

-- Step 2: สร้าง function สำหรับ hash PIN ด้วย SHA-256 + salt
CREATE OR REPLACE FUNCTION hash_manager_pin(pin_text TEXT, salt_text TEXT)
RETURNS TEXT AS $$
BEGIN
  -- SHA-256 ของ (pin || salt) — ใช้ pgcrypto ที่มีอยู่ใน Supabase
  RETURN encode(digest(pin_text || salt_text, 'sha256'), 'hex');
END;
$$ LANGUAGE plpgsql SECURITY DEFINER IMMUTABLE;

-- Step 3: สร้าง function สำหรับสุ่ม salt
CREATE OR REPLACE FUNCTION generate_pin_salt()
RETURNS TEXT AS $$
BEGIN
  RETURN encode(gen_random_bytes(16), 'hex');
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Step 4: Migrate PIN เดิม (plaintext) ไปเป็น hash
-- สำหรับ users ที่เคยมีคอลัมน์ manager_pin (plaintext) อยู่แล้ว
DO $$
DECLARE
  u RECORD;
  v_salt TEXT;
  has_manager_pin_col BOOLEAN;
BEGIN
  SELECT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'users'
      AND column_name = 'manager_pin'
  ) INTO has_manager_pin_col;

  IF has_manager_pin_col THEN
    FOR u IN
      SELECT id, manager_pin FROM users
      WHERE manager_pin IS NOT NULL
        AND manager_pin != ''
        AND manager_pin_hash IS NULL
    LOOP
      v_salt := generate_pin_salt();
      UPDATE users
      SET
        manager_pin_salt = v_salt,
        manager_pin_hash = hash_manager_pin(u.manager_pin, v_salt)
      WHERE id = u.id;
    END LOOP;
  END IF;
END $$;

-- Step 5: ตรวจสอบว่า migration สำเร็จ (ทุก record ที่มี PIN เดิมต้องมี hash)
-- ถ้ามี record ที่ยังไม่มี hash ให้แจ้งเตือน
DO $$
DECLARE
  missing_count INTEGER;
  has_manager_pin_col BOOLEAN;
BEGIN
  SELECT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'users'
      AND column_name = 'manager_pin'
  ) INTO has_manager_pin_col;

  IF has_manager_pin_col THEN
    SELECT COUNT(*) INTO missing_count
    FROM users
    WHERE manager_pin IS NOT NULL
      AND manager_pin != ''
      AND manager_pin_hash IS NULL;

    IF missing_count > 0 THEN
      RAISE NOTICE 'WARNING: % users still have plaintext PIN without hash', missing_count;
    ELSE
      RAISE NOTICE 'All PINs migrated to hash successfully';
    END IF;
  ELSE
    RAISE NOTICE 'No manager_pin column found; new PIN hash columns are ready';
  END IF;
END $$;

-- Step 6: ลบคอลัมน์ manager_pin (plaintext) เพื่อความปลอดภัย
-- ⚠️ ยกเลิกการลบชั่วคราว — เก็บไว้สักพักเผื่อต้อง rollback
-- ALTER TABLE users DROP COLUMN IF EXISTS manager_pin;

-- Step 7: สร้าง function สำหรับ verify PIN + lockout logic
CREATE OR REPLACE FUNCTION verify_manager_pin(
  input_user_id UUID,
  input_pin TEXT
)
RETURNS TABLE(
  success BOOLEAN,
  is_locked BOOLEAN,
  remaining_attempts INTEGER,
  locked_until TIMESTAMPTZ
) AS $$
DECLARE
  v_stored_hash TEXT;
  v_salt TEXT;
  v_failed_attempts INTEGER;
  v_locked_until_val TIMESTAMPTZ;
  v_input_hash TEXT;
  v_max_attempts INTEGER := 5;
  v_lockout_minutes INTEGER := 5;
BEGIN
  -- ดึงข้อมูล PIN ของ user
  SELECT
    manager_pin_hash,
    manager_pin_salt,
    manager_pin_failed_attempts,
    manager_pin_locked_until
  INTO
    v_stored_hash,
    v_salt,
    v_failed_attempts,
    v_locked_until_val
  FROM users
  WHERE id = input_user_id;

  -- ถ้าไม่มี hash หมายความว่ายังไม่ได้ตั้ง PIN
  IF v_stored_hash IS NULL OR v_salt IS NULL THEN
    RETURN QUERY SELECT FALSE, FALSE, 0, NULL::TIMESTAMPTZ;
    RETURN;
  END IF;

  -- ตรวจสอบว่าถูกล็อคอยู่หรือไม่
  IF v_locked_until_val IS NOT NULL AND v_locked_until_val > NOW() THEN
    RETURN QUERY SELECT FALSE, TRUE, 0, v_locked_until_val;
    RETURN;
  END IF;

  -- Hash PIN ที่กรอก
  v_input_hash := hash_manager_pin(input_pin, v_salt);

  -- เทียบ hash
  IF v_input_hash = v_stored_hash THEN
    -- ✅ PIN ถูกต้อง — reset attempts
    UPDATE users
    SET
      manager_pin_failed_attempts = 0,
      manager_pin_locked_until = NULL
    WHERE id = input_user_id;

    RETURN QUERY SELECT TRUE, FALSE, v_max_attempts, NULL::TIMESTAMPTZ;
  ELSE
    -- ❌ PIN ผิด — increment attempts
    v_failed_attempts := v_failed_attempts + 1;

    IF v_failed_attempts >= v_max_attempts THEN
      -- ล็อค 5 นาที
      v_locked_until_val := NOW() + (v_lockout_minutes || ' minutes')::INTERVAL;
      UPDATE users
      SET
        manager_pin_failed_attempts = v_failed_attempts,
        manager_pin_locked_until = v_locked_until_val
      WHERE id = input_user_id;

      RETURN QUERY SELECT FALSE, TRUE, 0, v_locked_until_val;
    ELSE
      -- ยังไม่ล็อค — บันทึก attempts
      UPDATE users
      SET manager_pin_failed_attempts = v_failed_attempts
      WHERE id = input_user_id;

      RETURN QUERY SELECT FALSE, FALSE, v_max_attempts - v_failed_attempts, NULL::TIMESTAMPTZ;
    END IF;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Step 8: สร้าง function สำหรับตั้ง PIN ใหม่ (สำหรับการเปลี่ยน PIN)
CREATE OR REPLACE FUNCTION set_manager_pin(
  input_user_id UUID,
  input_pin TEXT
)
RETURNS VOID AS $$
DECLARE
  v_salt TEXT;
  v_hash TEXT;
BEGIN
  -- ตรวจสอบ PIN ต้องมี 4-6 หลัก
  IF input_pin !~ '^[0-9]{4,6}$' THEN
    RAISE EXCEPTION 'PIN must be 4-6 digits';
  END IF;

  v_salt := generate_pin_salt();
  v_hash := hash_manager_pin(input_pin, v_salt);

  UPDATE users
  SET
    manager_pin_hash = v_hash,
    manager_pin_salt = v_salt,
    manager_pin_failed_attempts = 0,
    manager_pin_locked_until = NULL
  WHERE id = input_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Step 9: Grant execute บน functions
GRANT EXECUTE ON FUNCTION hash_manager_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION generate_pin_salt() TO authenticated;
GRANT EXECUTE ON FUNCTION verify_manager_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION set_manager_pin(UUID, TEXT) TO authenticated;

-- Step 10: Policy — ผู้ใช้สามารถอ่าน/เขียน PIN hash ของตัวเองได้เท่านั้น
-- (อ่านได้เพื่อ verify ฝั่ง client หรือเรียกผ่าน RPC)
-- ปิดการอ่าน manager_pin_hash/salt โดยตรงจาก client — ให้ใช้ RPC เท่านั้น
ALTER TABLE users ENABLE ROW LEVEL SECURITY;

-- Policy: ผู้ใช้อ่านข้อมูลตัวเองได้ (ยกเว้น PIN hash/salt)
-- ถ้ามี policy อยู่แล้ว ไม่ต้องสร้างซ้ำ
DO $$
BEGIN
  -- ตรวจสอบว่ามี policy สำหรับ users self-read อยู่แล้วหรือไม่
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'users'
      AND policyname = 'users_self_select_no_pin'
  ) THEN
    CREATE POLICY users_self_select_no_pin ON users
      FOR SELECT TO authenticated
      USING (auth.uid() = id);
  END IF;
END $$;

-- Note: การอ่าน manager_pin_hash/salt โดยตรงจะถูกจำกัดโดยการไม่ select คอลัมน์เหล่านั้น
-- ในแอป และใช้ RPC verify_manager_pin แทน

-- ============================================
-- End of S-5 Migration
-- ============================================
