-- ============================================
-- S-13: RLS Audit Script
-- ============================================
-- รันสคริปต์นี้บน Supabase SQL Editor เพื่อตรวจสอบว่า
-- ทุกตาราง pos_* มี RLS เปิดอยู่และมี policy อย่างน้อย 1 รายการ
-- ============================================

SELECT
  t.tablename AS table_name,
  t.schemaname AS schema,
  c.relrowsecurity AS rls_enabled,
  CASE
    WHEN NOT c.relrowsecurity THEN '❌ RLS NOT ENABLED'
    WHEN count(pol.polname) > 0 THEN '✅ RLS enabled with policies'
    ELSE '⚠️ RLS enabled but NO policies'
  END AS status,
  coalesce(array_agg(pol.polname::text) FILTER (WHERE pol.polname IS NOT NULL), ARRAY[]::text[]) AS policy_names
FROM pg_tables t
JOIN pg_class c ON c.relname = t.tablename
JOIN pg_namespace n ON n.nspname = t.schemaname AND n.oid = c.relnamespace
LEFT JOIN pg_policy pol ON pol.polrelid = c.oid
WHERE t.tablename LIKE 'pos_%'
  AND t.schemaname = 'public'
GROUP BY t.tablename, t.schemaname, c.relrowsecurity
ORDER BY t.tablename;

-- ตรวจสอบตารางที่ไม่มี RLS (ควรเป็น result ว่าง)
SELECT
  tablename AS table_name,
  '❌ RLS NOT ENABLED — FIX IMMEDIATELY' AS warning
FROM pg_tables t
JOIN pg_class c ON c.relname = t.tablename
WHERE t.tablename LIKE 'pos_%'
  AND t.schemaname = 'public'
  AND c.relrowsecurity = false
ORDER BY tablename;

-- ตรวจสอบตารางที่มี RLS แต่ไม่มี policy (ข้อมูลจะไม่สามารถอ่านได้)
SELECT
  tablename AS table_name,
  '⚠️ RLS enabled but NO policies — data inaccessible' AS warning
FROM pg_tables t
JOIN pg_class c ON c.relname = t.tablename
LEFT JOIN pg_policy pol ON pol.polrelid = c.oid
WHERE t.tablename LIKE 'pos_%'
  AND t.schemaname = 'public'
  AND c.relrowsecurity = true
  AND pol.polname IS NULL
GROUP BY t.tablename
ORDER BY tablename;

-- ============================================
-- End of S-13 Audit Script
-- ============================================
