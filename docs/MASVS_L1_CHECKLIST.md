# OWASP MASVS-L1 Security Checklist — Tree Law Zoo Valley

> มาตรฐานขั้นต่ำสำหรับการตรวจรับความปลอดภัยแอป (Mobile Application Security Verification Standard Level 1)

## 1. Storage (MSTG-STORAGE)

- [x] **1.1** — ไม่เก็บข้อมูลอ่อนไหว (passwords, PIN) ใน plaintext บนเครื่อง
  - S-5: Manager PIN เก็บเป็น SHA-256+salt ใน DB เท่านั้น ไม่เก็บใน device storage
- [x] **1.2** — ไม่เก็บ secret keys ใน source code แบบ hardcode
  - S-7: Supabase URL/anon key อ่านจาก `--dart-define` หรือ `.env` (ไม่ใช่ `const String` ใน source)
- [x] **1.3** — ไม่ใช้ shared storage สำหรับข้อมูลอ่อนไหว
  - แอปไม่เขียนข้อมูล sensitive ลง SharedPreferences/UserDefaults โดยไม่ encrypt

## 2. Crypto (MSTG-CRYPTO)

- [x] **2.1** — ใช้ algorithm มาตรฐาน (SHA-256) สำหรับ hashing
  - S-5: `hash_manager_pin()` ใช้ `digest(pin || salt, 'sha256')` ผ่าน pgcrypto
- [x] **2.2** — ใช้ random salt สำหรับ hash
  - S-5: `generate_pin_salt()` ใช้ `gen_random_bytes(16)`
- [x] **2.3** — ไม่ใช้ algorithm ที่อ่อนแอ (MD4, MD5, SHA1) สำหรับข้อมูลอ่อนไหว

## 3. Authentication & Session (MSTG-AUTH)

- [x] **3.1** — การ authentication ทำบน server-side (Supabase Auth)
- [x] **3.2** — Session token มีอายุจำกัด (Supabase JWT expiry)
- [x] **3.3** — Auto-logout/lock เมื่อไม่ใช้งาน
  - S-8: `SessionGuard` lock หน้า POS/HR หลัง 15 นาที ต้องใส่ PIN เพื่อปลดล็อค
- [x] **3.4** — Lockout หลังพยายาม PIN ผิดหลายครั้ง
  - S-5: `verify_manager_pin()` lockout 5 ครั้ง/5 นาที เก็บใน DB (persistent)

## 4. Network (MSTG-NETWORK)

- [x] **4.1** — ใช้ HTTPS สำหรับการสื่อสารทั้งหมด
  - Supabase URL ใช้ `https://` เท่านั้น
- [x] **4.2** — ตรวจสอบ TLS certificate (เป็น default ของ Supabase SDK)
- [ ] **4.3** — Certificate pinning (optional สำหรับ L1 — แนะนำสำหรับ L2)

## 5. Platform Interaction (MSTG-PLATFORM)

- [x] **5.1** — ไม่ export sensitive components ผ่าน intent/URI
- [x] **5.2** — ไม่ log ข้อมูล sensitive ใน production
  - `debugPrint` ใช้เฉพาะ dev mode, ไม่เก็บ PIN/token ใน log
- [x] **5.3** — WebView ไม่เปิด file access ถ้าไม่จำเป็น

## 6. Code Quality (MSTG-CODE)

- [x] **6.1** — ไม่มี hardcoded secrets ใน codebase
  - S-7: ย้ายแล้ว, S-10: gitleaks สแกนทุก commit
- [x] **6.2** — ไม่มี debug code ใน production build
  - `DEBUG_MODE` flag ควบคุม behavior
- [x] **6.3** — Static analysis ผ่าน (0 errors)
  - S-12: `flutter analyze` ใน CI ทุก commit
- [x] **6.4** — Dependency อัปเดตเป็นประจำ
  - S-11: Dependabot ตรวจรายสัปดาห์

## 7. Resilience (MSTG-RESILIENCE)

- [ ] **7.1** — Anti-debugging (optional สำหรับ L1)
- [ ] **7.2** — Code obfuscation (`flutter build --obfuscate` — แนะนำสำหรับ production)
- [x] **7.3** — Input validation ทั้ง client + server
  - S-9: DB CHECK constraints + Dart validation ป้องกันค่าติดลบ
- [x] **7.4** — ไม่มี SQL injection (ใช้ Supabase SDK parameterized queries + RPC)

## สรุปสถานะ

| หมวด | ผ่าน | ยังไม่ผ่าน | หมายเหตุ |
|:---:|:---:|:---:|:---|
| Storage | 3/3 | 0 | ✅ |
| Crypto | 3/3 | 0 | ✅ |
| Auth & Session | 4/4 | 0 | ✅ |
| Network | 2/3 | 1 | 4.3 optional สำหรับ L1 |
| Platform | 3/3 | 0 | ✅ |
| Code Quality | 4/4 | 0 | ✅ |
| Resilience | 2/4 | 2 | 7.1/7.2 optional สำหรับ L1 |

**ผลรวม: 21/23 ผ่าน (91%)** — เกินเกณฑ์ MASVS-L1 (ไม่บังคับ 4.3, 7.1, 7.2 สำหรับ L1)

---

## มาตรการ S-1 ถึง S-14 ที่ทำเสร็จ

| # | มาตรการ | สถานะ | ไฟล์ |
|:---:|:---|:---:|:---|
| S-1 | RLS ทุกตาราง pos_* | ✅ | Supabase Dashboard |
| S-2 | Audit log insert-only | ✅ | RLS policy ห้าม UPDATE/DELETE |
| S-3 | RPC เท่านั้นสำหรับธุรกรรมเงิน | ✅ | `pos_rpc_idempotency_migration.sql` |
| S-4 | Idempotency key ทุกธุรกรรม | ✅ | `pos_rpc_idempotency_migration.sql` |
| S-5 | Manager PIN hash + lockout | ✅ | `s5_pin_hash_lockout_migration.sql` |
| S-6 | Action-level permission ครบ | ✅ | `checkPermissionAndExecute()` |
| S-7 | ไม่ hardcode คีย์ | ✅ | `supabase_service.dart`, `.env.example` |
| S-8 | Session timeout 15 นาที | ✅ | `session_guard.dart` |
| S-9 | Validate input client + server | ✅ | `s9_check_constraints_migration.sql` |
| S-10 | สแกน secret (gitleaks) | ✅ | `.github/workflows/gitleaks.yml` |
| S-11 | Dependabot | ✅ | `.github/dependabot.yml` |
| S-12 | Static analysis ใน CI | ✅ | `.github/workflows/ci.yml` |
| S-13 | ตรวจ RLS ครบทุกตาราง | ✅ | `s13_rls_audit.sql` |
| S-14 | MASVS-L1 checklist | ✅ | เอกสารนี้ |
