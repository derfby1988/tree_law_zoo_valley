# แผนการพัฒนาระบบลงชื่อเข้าใช้ผ่าน Social Login (Google, LINE และ Facebook)

> **สถานะเอกสาร:** แผนการดำเนินงานที่ยืนยันแนวทางแล้ว (Confirmed Architecture & Phased Plan — ยังไม่เริ่ม Implement)  
> **ขอบเขตหลัก:** เพิ่มช่องทางลงชื่อเข้าใช้ผ่าน **Google**, **LINE** และ **Facebook** บน **`LoginPage` เดิม** ใน `lib/main.dart` สำหรับ **Android และ Web** (ซ่อนบน iOS ชั่วคราวด้วย Feature Flag จนถึง Phase 7) โดยยังคงระบบลงชื่อเข้าใช้เดิม (Email / เบอร์โทรศัพท์ / ชื่อผู้ใช้), Guest Mode และ Return-Route Flags (`returnToMenu`, `returnToBooking`, `returnToRoomBooking`) ไว้ครบถ้วน

---

## 1. ภาพรวม, การตัดสินใจที่ยืนยันแล้ว และแผนงานราย Phase

### 1.1 เป้าหมายของระบบ
1. เพิ่มความสะดวกให้ลูกค้าสามารถเข้าสู่ระบบและสมัครสมาชิกอัตโนมัติด้วยบัญชี **Google**, **LINE** และ **Facebook** ภายในหน้า `LoginPage` เดิม
2. ส่งมอบแบบ **ทีละ Phase และทีละ Provider (Google → LINE → Facebook)** โดยเปิดใช้งานบน **Android และ Web** ก่อน และซ่อนปุ่ม Social บน iOS ชั่วคราวด้วย Flag จนกว่าจะเพิ่ม Sign in with Apple ใน Phase 7
3. อุดช่องโหว่ด้านฐานข้อมูล, สิทธิ์การใช้งาน (`PermissionService`), การระงับบัญชี (`is_active`), การป้องกัน Auto-Link ข้ามสิทธิ์ (`staff`/`owner`/`admin`), การบังคับกรอกเบอร์โทรศัพท์ก่อนเข้าใช้งานแอป (`CompletePhonePage`) และการจัดการ Secrets ตามมาตรฐาน **OWASP MASVS-L1** (`docs/MASVS_L1_CHECKLIST.md`)

### 1.2 สรุปการตัดสินใจที่ยืนยันแล้ว (Confirmed Decisions)

| หัวข้อ | แนวทางที่เลือกและล็อกไว้ในแผน | ผลกระทบหลักต่อการออกแบบ |
|---|---|---|
| **1. iOS & Apple Guideline 4.8** | **ซ่อนปุ่ม Social Login บน iOS ชั่วคราวด้วย Flag** (`ENABLE_IOS_SOCIAL_LOGIN=false`) เปิดใช้งาน **Android + Web** ก่อน | ข้ามงาน Config iOS Native (`Info.plist`, `AppDelegate.swift`) และ **Sign in with Apple** ไปอยู่ใน **Phase 7 (Deferred iOS Rollout)** |
| **2. บัญชี LINE / Facebook ที่ไม่มี Email** | **ใช้ Synthetic Email ใน `auth.users` + เก็บ `public.users.email = NULL`** (กรอกอีเมลจริงเพิ่มทีหลังได้ในโปรไฟล์) | ใช้ partial unique index `WHERE email IS NOT NULL`, ติด flag `is_synthetic_email: true`, ซ่อนอีเมลจำลองจาก UI และกัน `ForgotPasswordDialog` ไม่ให้ส่ง OTP ไปยังอีเมลจำลอง |
| **3. นโยบายรวมบัญชีเมื่อ Email ซ้ำ** | **Auto-Link เฉพาะกลุ่ม `customer` (เมื่อ Email Verified) — ห้าม Auto-Link กลุ่ม `staff` / `owner` / `admin`** | บัญชีพนักงาน/ผู้บริหารต้องล็อกอินด้วยรหัสเดิมและกดผูกเองใน `UserProfilePage` (`explicitly_linked = true`); LINE บังคับฝั่ง Edge Function, Google/Facebook บังคับผ่าน `verify_social_login_allowed()` + `PostAuthHandler` |
| **4. Mobile SDK สำหรับ LINE & Facebook** | **LINE ใช้ Native SDK (`flutter_line_sdk`) + Web PKCE** / **Facebook ใช้ System Browser (`signInWithOAuth`)** | Android ใช้ `flutter_line_sdk` (สลับเข้าแอป LINE ทันที) ส่วน Facebook ใช้ Chrome Custom Tabs / Web Browser ลดปัญหา Limited Login / ATT และไม่ต้องฝัง Client Token ในแอป |
| **5. การเก็บเบอร์โทรศัพท์หลังสมัครครั้งแรก** | **บังคับกรอกเบอร์โทรศัพท์ไทย 10 หลัก (`^0[689]\d{8}$`) ก่อนเข้าใช้งานแอป** | สร้างหน้า `CompletePhonePage` (`PopScope(canPop: false)`) + RPC `complete_social_user_phone(p_phone)` + Partial Unique Index บน `public.users.phone`; บังคับตรวจทั้งใน `PostAuthHandler` และ `AuthStateObserver` / App Startup; **ระบบจะดึงและ normalize เบอร์โทรจาก Social/Auth metadata อัตโนมัติ (เช่น `+668...` → `08...`) หากถูกต้อง (`^0[689]\d{8}$`) และไม่ซ้ำ ให้บันทึกและข้าม `CompletePhonePage` ทันที** (แต่หากไม่มี/ไม่ถูกต้อง/ซ้ำ ให้เข้า `CompletePhonePage`) |

### 1.3 สถานะเทคโนโลยีปัจจุบันในโปรเจกต์
| รายการ | ค่าปัจจุบันที่ตรวจพบในโปรเจกต์ | ไฟล์อ้างอิง |
|---|---|---|
| Flutter / Dart SDK | `sdk: ^3.10.0` | `pubspec.yaml` |
| Supabase SDK | `supabase_flutter: ^2.3.4` (lock ที่ `2.12.0` พร้อม `app_links` และ `url_launcher`) | `pubspec.yaml`, `pubspec.lock` |
| Auth Flow ปัจจุบัน | `AuthFlowType.implicit` (ต้องเปลี่ยนเป็น `pkce` ใน Phase 1) | `lib/services/supabase_service.dart` (L50–52) |
| Android App ID / Min SDK | `com.treelawzoo.tree_law_zoo_valley` / `minSdk = 30` | `android/app/build.gradle.kts` |
| iOS Bundle ID | `com.treelawzoo.treeLawZooValley` (ซ่อน Social Login ชั่วคราวด้วย Flag จนถึง Phase 7) | `ios/Runner/Info.plist`, `AppDelegate.swift` |
| Web Entry | `web/index.html` | `web/index.html` |
| หน้า Login เดิม | `LoginPage` (`_LoginPageState`) รองรับ Email / Phone / Username | `lib/main.dart` (L1061–1548) |
| ระบบสิทธิ์ & ความปลอดภัย | `UserGroupService`, `PermissionService`, `SessionGuard`, `gitleaks` | `docs/MASVS_L1_CHECKLIST.md` |

### 1.4 ตารางสรุป Phase ทั้งหมด (Phase 0 – Phase 6 และ Phase 7 ที่เลื่อนไปอนาคต)

| Phase | ชื่อ Phase | เป้าหมายหลัก | สิ่งที่ส่งมอบ (Deliverables) | เงื่อนไขก่อนหน้า | เกณฑ์ผ่าน (Exit Gate) |
|:---:|---|---|---|---|---|
| **0** | Prerequisites, Developer Consoles & Compliance | เตรียมบัญชีนักพัฒนา, Deep Link Scheme (Android), Web Redirect URLs, นโยบายความเป็นส่วนตัว และกลยุทธ์ Secrets | App IDs / OAuth Clients, Callback URIs, Privacy/Terms/Data Deletion URLs | ไม่มี | URL/Scheme ครบสำหรับ Android & Web และพร้อมตั้งค่าบน Supabase |
| **1** | Core Auth, Deep Link & Database Foundation | ปรับโครงสร้าง DB, ปิดช่องโหว่ Fail-Open, ย้ายเป็น `pkce`, สร้าง RPC ป้องกันสิทธิ์และบันทึกเบอร์โทร, ตั้ง Deep Link Android & `PostAuthHandler` | `social_auth_foundation_migration.sql`, PKCE migration, Android Deep Link, `SocialAuthService` + `PostAuthHandler`, แก้ avatar URL helper | Phase 0 | `handle_new_user()` รองรับ `email IS NULL` + unique `username` + กลุ่ม `customer`, มี RPC `complete_social_user_phone` & `verify_social_login_allowed`, Recovery เดิมไม่พัง |
| **2** | Reuse & Extend Existing `LoginPage` UI, `CompletePhonePage` & Feature Flags | ต่อเติมปุ่ม Social บน `LoginPage` เดิม (ซ่อนบน iOS ด้วย `ENABLE_IOS_SOCIAL_LOGIN=false`) และสร้างหน้าบังคับกรอกเบอร์โทร `CompletePhonePage` | `lib/widgets/social_login_buttons.dart`, `lib/pages/complete_phone_page.dart`, อัปเดต `LoginPage` ใน `lib/main.dart`, Error mapper ภาษาไทย | Phase 1 | Login เดิมทำงาน 100%, เปิด/ปิด Flag แยก Provider & iOS ได้, `CompletePhonePage` บล็อกการเข้าแอปจนกว่าจะมีเบอร์โทร |
| **3** | Google Sign-In Integration (Android & Web) | เปิดใช้งาน Google Login ทั้ง Android (Native ID Token) และ Web (`signInWithOAuth`) | Google Cloud Web/Android OAuth IDs, Supabase Google Provider, `--dart-define`/`.env.example`, Sign-in/out flow | Phase 2 | ล็อกอิน/สมัครด้วย Google ผ่านทั้ง Android & Web, บังคับผ่าน `CompletePhonePage` ครั้งแรก และกลับหน้า `returnTo*` ถูกต้อง |
| **4** | LINE Login Integration (Android & Web) | เปิดใช้งาน LINE Login (`flutter_line_sdk` บน Android + PKCE บน Web + Edge Function) | LINE Login Channel + Email scope, Edge Function `supabase/functions/line-auth`, Android SDK + Web PKCE | Phase 2 | ล็อกอินด้วย LINE ผ่านทั้งมี/ไม่มี email (`is_synthetic_email`), Verify nonce ผ่าน, ห้าม Auto-Link เข้า `staff`/`admin` |
| **5** | Facebook Login Integration (Android & Web) | เปิดใช้งาน Facebook Login (`signInWithOAuth`) พร้อม Data Deletion Callback | Meta App + Redirect URIs, Edge Function `supabase/functions/facebook-data-deletion`, `signInWithOAuth` | Phase 2 | ล็อกอินด้วย Facebook ผ่านทั้งมี/ไม่มี email บน Android & Web, Data Deletion Callback ตอบ Meta ถูกต้อง |
| **6** | Account Linking, Profile UX, Security Hardening & Release Readiness | ผูก/ถอดบัญชี Social ในโปรไฟล์, แก้ Dialog รหัสผ่าน/อีเมลจำลอง, ทดสอบความแกร่งความปลอดภัยและปล่อย Android/Web | ส่วน "บัญชีที่เชื่อมต่อ" ใน `UserProfilePage`, อัปเดต `ChangePasswordDialog`/`ForgotPasswordDialog`, Test Matrix ครบ | Phase 3–5 | ผ่าน Test Matrix (Android & Web), `flutter analyze` + `gitleaks` + RLS Audit ผ่าน 100% |
| **7** | *(Deferred / Future)* iOS Social Login Rollout & Sign in with Apple | เปิดใช้ Social Login บน iOS พร้อม Sign in with Apple ตามข้อกำหนด App Store Guideline 4.8 | `Info.plist` URL schemes & `GIDClientID`, `AppDelegate.swift`, Sign in with Apple, เปิด `ENABLE_IOS_SOCIAL_LOGIN=true` | Phase 6 + Apple Developer Account | ผ่านทดสอบบนเครื่อง iOS จริงทุก Provider + Sign in with Apple และผ่านเกณฑ์ App Store Review |

---

## 2. วิเคราะห์ช่องว่างของระบบปัจจุบันก่อนเริ่มทำ (Codebase Gap Analysis)

จากการตรวจสอบซอร์สโค้ดจริง พบ **6 ประเด็นสำคัญ** ที่ต้องแก้ไขใน **Phase 1** ก่อนต่อเชื่อม Google, LINE และ Facebook:

1. **Auth Flow ยังเป็น `implicit` (`lib/services/supabase_service.dart` บรรทัด 50–52)**
   - ปัจจุบัน `Supabase.initialize(...)` ตั้งค่า `authFlowType: AuthFlowType.implicit` ซึ่งไม่ปลอดภัยเท่า `PKCE` สำหรับ Mobile OAuth Redirect และส่งผลต่อ `signInWithOAuth`
   - **แนวทางแก้ไข:** เปลี่ยนเป็น `AuthFlowType.pkce` และทดสอบ regression กับ Password Recovery Flow ใน `lib/auth_state_observer.dart` และ `docs/SUPABASE_AUTH_RECOVERY_SETUP.md` (ทั้ง PKCE `?code=` และ OTP 6 หลัก)

2. **`MyApp` และ `LoginPage` ยังไม่รองรับ OAuth Callback / Web Redirect Reload / Phone Gate on Startup (`lib/main.dart` บรรทัด 74–79, 187, 1061–1299)**
   - `MyApp` เริ่มต้นที่ `MyHomePage(isGuestMode: true)` เสมอ และ `_MyHomePageState` เก็บ `final currentUser = Supabase.instance.client.auth.currentUser;` ไว้เพียงครั้งเดียวตอนสร้าง State
   - `_LoginPageState._login()` รองรับเฉพาะผลลัพธ์แบบ synchronous จาก `SupabaseService.signInWithEmail()` เท่านั้น ไม่มี `onAuthStateChange` listener สำหรับรับ Session ที่กลับมาจาก Browser OAuth
   - บน **Flutter Web** การทำ `signInWithOAuth` จะเปลี่ยนหน้าไปยัง Provider แล้ว Redirect กลับมาที่แอป (Reload ทั้งหน้า) ทำให้ state ของ `LoginPage` รวมถึงค่า `returnToMenu`, `returnToBooking`, `returnToRoomBooking` หายไป
   - หากผู้ใช้ปิดแอป/รีเฟรชหน้าเว็บกลางคันในจังหวะที่กำลังค้างอยู่ที่ `CompletePhonePage` (ยังไม่ได้กรอกเบอร์โทร) การเปิดแอปใหม่ต้องไม่ปล่อยให้ข้ามเข้าไปใช้งานใน User Mode
   - **แนวทางแก้ไข:** บันทึก Pending Return Route ลง `SharedPreferences` ก่อนยิง OAuth และให้ `PostAuthHandler` + `AuthStateObserver` / App Startup ตรวจสถานะ `is_active`, นโยบายสิทธิ์ และเบอร์โทรศัพท์ (`public.users.phone`) ทุกครั้งที่มี Session

3. **DB Trigger `handle_new_user()` และตาราง `public.users` ยังไม่รองรับ Social Users (`database_schema_updated.sql`)**
   - `public.users.email` กำหนดเป็น `VARCHAR(255) UNIQUE NOT NULL` → จะ **Error ทันที** เมื่อผู้ใช้ LINE หรือ Facebook สมัครโดยไม่มีอีเมล
   - `public.users.username` กำหนดเป็น `UNIQUE` และสร้างจาก `split_part(new.email, '@', 1)` → ถ้ามีผู้ใช้ 2 คนที่ชื่อหน้า `@` ซ้ำกัน (เช่น `somchai@gmail.com` กับ `somchai@hotmail.com`) หรือ `email` เป็น `NULL` การ `INSERT` จะล้มเหลวทันที
   - `public.users.phone` ยังไม่มี Partial Unique Index และยังไม่มี RPC สำหรับบันทึกเบอร์โทรของ Social User ที่ตรวจรูปแบบ + ความซ้ำซ้อนฝั่ง Server
   - Trigger ปัจจุบันยังไม่ได้ดึง `avatar_url` จาก Social metadata (`picture`, `avatar_url`, `pictureUrl`) มาใส่ใน `public.users`
   - **แนวทางแก้ไข:** ปรับ `public.users.email` ให้ยอมรับ `NULL` (ใช้ partial unique index `WHERE email IS NOT NULL`), สร้าง partial unique index บน `phone` (`WHERE phone IS NOT NULL AND phone <> ''`), สร้างฟังก์ชันสุ่มต่อท้าย `username` ให้ไม่ซ้ำ, และ Sync `full_name` + `avatar_url` อย่างปลอดภัย

4. **ช่องโหว่ Fail-Open Permission สำหรับผู้ใช้ใหม่ & ความเสี่ยง Auto-Link ข้ามสิทธิ์ (`lib/services/permission_service.dart` บรรทัด 44–58, 109–113)**
   - ใน `PermissionService.loadPermissions()` หากผู้ใช้ใหม่ยังไม่มีแถวใน `user_group_members` (`groupIds.isEmpty`) ระบบจะล้าง cache เป็นเซตว่าง แต่ `canAccessPage()` / `canAccessPageSync()` คืนค่า `true` (เข้าได้ทุกหน้า)!
   - นอกจากนี้ Supabase Built-in OAuth (Google / Facebook) มีพฤติกรรม Auto-Link บัญชีที่มีอีเมล Verified ตรงกันโดยอัตโนมัติ ซึ่งหากไม่ป้องกัน จะเสี่ยงต่อบัญชีกลุ่ม `staff` / `owner` / `admin`
   - **แนวทางแก้ไข:** ให้ DB Trigger `handle_new_user()` ผูกผู้ใช้ใหม่เข้ากลุ่ม Default (`customer` / `ลูกค้า`) ใน `user_group_members` อัตโนมัติ, ปิด Fail-Open ใน `PermissionService`, และบังคับนโยบาย **"Auto-Link เฉพาะกลุ่ม `customer` — ห้าม Auto-Link กลุ่ม `staff` / `owner` / `admin`"** ทั้งใน Edge Function (`line-auth`) และใน `verify_social_login_allowed()` + `PostAuthHandler`

5. **การตรวจสอบสถานะถูกระงับบัญชี (`is_active == false`) ข้ามได้ผ่าน Social Login (`lib/services/supabase_service.dart` บรรทัด 71–85)**
   - ปัจจุบันการเช็ก `users.is_active == false` เพื่อเตะ `signOut()` ถูกเขียนไว้เฉพาะใน `SupabaseService.signInWithEmail()` เท่านั้น
   - **แนวทางแก้ไข:** รวมการตรวจสอบ `is_active` ไปไว้ใน `PostAuthHandler` กลาง (สำหรับทุก Provider) และใน Edge Function `line-auth` ก่อนออก Session

6. **การโหลดรูปโปรไฟล์ภายนอก, อีเมลจำลอง และ Dialog เปลี่ยนรหัสผ่าน (`lib/pages/user_profile_page.dart` & `lib/widgets/change_password_dialog.dart`)**
   - `_getOptimizedAvatarUrl()` ใน `UserProfilePage` (บรรทัด 130–155) เติม query string ของ Supabase Image Transformation (`width=100&height=100&quality=70&format=jpeg`) ให้กับ URL ที่ขึ้นต้นด้วย `https://` **ทุกตัว** ทำให้ URL รูปจาก Google / LINE / Facebook เสีย
   - `ChangePasswordDialog` บังคับให้กรอก "รหัสผ่านปัจจุบัน" (Social user ยังไม่มีรหัสผ่าน) และ `ForgotPasswordDialog` อาจรับอีเมลจำลอง (`@social.treelawzoo.local`) ถ้าไม่ซ่อน/กันไว้

---

## 3. สถาปัตยกรรมภาพรวมและเปรียบเทียบ 3 Providers

### 3.1 ตารางเปรียบเทียบ Google, LINE และ Facebook (ตามแนวทางที่ตัดสินใจแล้ว)

| หัวข้อเปรียบเทียบ | Google (Phase 3) | LINE (Phase 4) | Facebook (Phase 5) |
|---|---|---|---|
| **แพลตฟอร์มเป้าหมาย (Phase 3–6)** | **Android + Web** *(ซ่อนบน iOS ด้วย Flag จนถึง Phase 7)* | **Android + Web** *(ซ่อนบน iOS ด้วย Flag จนถึง Phase 7)* | **Android + Web** *(ซ่อนบน iOS ด้วย Flag จนถึง Phase 7)* |
| **การรองรับใน Supabase Auth** | Built-in Provider | **Custom (Edge Function `line-auth`)** | Built-in Provider |
| **Flow บน Android** | Native `google_sign_in` → `signInWithIdToken` | **Native `flutter_line_sdk`** → `line-auth` Edge Function → `setSession` | **System Browser `signInWithOAuth(OAuthProvider.facebook)`** |
| **Flow บน Web** | `signInWithOAuth(OAuthProvider.google)` | **OAuth 2.1 + PKCE** → `line-auth` Edge Function → `setSession` | `signInWithOAuth(OAuthProvider.facebook)` |
| **กรณีไม่มี Email** | มี Email เสมอ (Verified) | **Synthetic Email** ใน `auth.users` + `public.users.email = NULL` | **Synthetic Email** ใน `auth.users` + `public.users.email = NULL` |
| **นโยบายรวมบัญชี (Email ซ้ำ)** | Auto-Link เฉพาะ `customer` (ห้าม `staff`/`owner`/`admin`) | Auto-Link เฉพาะ `customer` เมื่อ Email Verified (ห้าม `staff`/`owner`/`admin`) | Auto-Link เฉพาะ `customer` (ห้าม `staff`/`owner`/`admin`) |
| **การดึงเบอร์โทรจาก Provider โดยตรง** | OIDC ปกติไม่ส่ง *(ทำเพิ่มได้ผ่าน Google People API Sensitive Scope `user.phonenumbers.read` แต่ต้องผ่าน Google Verification)* | **ไม่ได้** (LINE Login API เปิดเฉพาะ `profile`, `openid`, `email`) | **ไม่ได้** (Meta ไม่เปิดสิทธิ์ดึงเบอร์โทรให้แอปทั่วไป) |
| **บังคับเบอร์โทรศัพท์ก่อนเข้าแอป** | บังคับผ่าน `CompletePhonePage` เฉพาะเมื่อ `public.users.phone` ว่าง *(ข้ามอัตโนมัติหากมีเบอร์เดิม หรือ auto-extract & normalize จาก metadata สำเร็จ)* | บังคับผ่าน `CompletePhonePage` เฉพาะเมื่อ `public.users.phone` ว่าง *(ข้ามอัตโนมัติหากมีเบอร์เดิม หรือ auto-extract & normalize จาก metadata สำเร็จ)* | บังคับผ่าน `CompletePhonePage` เฉพาะเมื่อ `public.users.phone` ว่าง *(ข้ามอัตโนมัติหากมีเบอร์เดิม หรือ auto-extract & normalize จาก metadata สำเร็จ)* |

### 3.2 แผนภาพสถาปัตยกรรม Auth Flow รวม (Unified Social Login Flow + Phone Gate)

```mermaid
flowchart TD
    A["LoginPage (lib/main.dart)"] -->|"Email / Phone / Username"| B["SupabaseService.signInWithEmail"]
    A -->|"Google Button (Android & Web)"| C["Android: google_sign_in -> signInWithIdToken / Web: signInWithOAuth"]
    A -->|"LINE Button (Android & Web)"| D["Android: flutter_line_sdk / Web: LINE OAuth PKCE"]
    A -->|"Facebook Button (Android & Web)"| E["Android & Web: signInWithOAuth (Facebook)"]

    D -->|"Token / PKCE Code"| F["Edge Function: line-auth (Check staff auto-link & is_active)"]
    F -->|"Verified Identity (Synthetic Email if no email)"| G["Supabase Auth (auth.users)"]
    B --> G
    C --> G
    E --> G

    G -->|"AFTER INSERT Trigger"| H["handle_new_user()"]
    H -->|"1. Upsert public.users (email NULL if synthetic, unique username, avatar, auto-normalize phone if valid & unique)"| I["public.users"]
    H -->|"2. Assign default 'customer' group"| J["user_group_members"]

    G -->|"Session Established / Startup Check"| K["PostAuthHandler"]
    K -->|"1. verify_social_login_allowed() (Block unlinked staff/admin + is_active)"| L{"Allowed & Active?"}
    L -->|"No"| M["signOut() + Show Error"]
    L -->|"Yes"| N{"Has valid public.users.phone?"}
    N -->|"No"| O["CompletePhonePage (PopScope locked, 10-digit Thai Phone)"]
    O -->|"RPC: complete_social_user_phone()"| P["PermissionService.loadPermissions(forceRefresh: true)"]
    N -->|"Yes"| P
    P --> Q["Restore returnToMenu / Booking / RoomBooking or MyHomePage(isGuestMode: false)"]
```

---

## 4. แผนการดำเนินงานแบ่งเป็น Phase ตามลำดับ

---

### Phase 0: Prerequisites, Developer Consoles & Compliance Readiness

#### เป้าหมาย (Objective)
จัดเตรียมบัญชีนักพัฒนา, โครงสร้าง URL/Deep Link สำหรับ Android & Web และข้อกำหนดด้านนโยบายความเป็นส่วนตัวให้ครบก่อนแก้ไขโค้ดและฐานข้อมูล

#### ขอบเขตงาน (Tasks Checklist)
- [ ] กำหนด **Custom Deep Link Scheme** สำหรับ Android: `com.treelawzoo.app://login-callback` และ **Web Origin URL** (เช่น `http://localhost:<port>` สำหรับ dev และ Production Web Domain)
- [ ] เตรียมบัญชีและสร้าง Project/App ใน 3 แพลตฟอร์ม (โฟกัส **Android + Web** ก่อน):
  - **Google Cloud Console:** OAuth Consent Screen (ชื่อแอป, โลโก้, Authorized domains, Scopes: `openid`, `email`, `profile`)
  - **LINE Developers Console:** สร้าง Provider + LINE Login Channel (รองรับ Android App และ Web App) และยื่นขอสิทธิ์ **Email address permission** (OpenID Connect)
  - **Meta for Developers:** สร้าง App ประเภท Consumer / Authenticate and request data from users with Facebook Login
- [ ] เตรียม URL สาธารณะสำหรับกรอกใน Consent Screen & App Review:
  - Privacy Policy URL (`นโยบายความเป็นส่วนตัว`)
  - Terms of Service URL (`ข้อกำหนดการใช้งาน`)
  - Data Deletion Callback URL สำหรับ Facebook (ชี้ไปที่ Edge Function ใน Phase 5)
- [ ] กำหนดนโยบายจัดการ Secrets ตาม S-7 และ S-10 (`docs/MASVS_L1_CHECKLIST.md`):
  - **Client Secrets (Google Web Secret, LINE Channel Secret, Facebook App Secret):** เก็บเฉพาะใน **Supabase Dashboard** หรือ **Supabase Edge Function Secrets** เท่านั้น
  - **Public Client IDs / Channel IDs & Feature Flags:** ส่งผ่าน `--dart-define` หรือ `config.env` (ไม่อยู่ใน Git) และประกาศเฉพาะตัวอย่างใน `.env.example`

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- Supabase Dashboard → Authentication → URL Configuration (Site URL & Redirect URLs)
- `.env.example` (วางแผนชื่อตัวแปรล่วงหน้า)

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] Callback/Redirect URLs และ Android Package Name (`com.treelawzoo.tree_law_zoo_valley`) ตรงกันทุกแพลตฟอร์มและลงทะเบียนใน Supabase Dashboard เรียบร้อย
- [ ] มี URL นโยบายความเป็นส่วนตัวและเงื่อนไขการใช้งานที่เข้าถึงได้จริงผ่าน HTTPS

---

### Phase 1: Core Auth, Deep Link & Database Foundation

#### เป้าหมาย (Objective)
วางรากฐานฐานข้อมูล, ป้องกันสิทธิ์ระดับ Server, อัปเกรดเป็น PKCE Auth Flow, ตั้งค่า Android Deep Link และสร้าง `PostAuthHandler` กลาง เพื่อให้ Social Login ทั้ง 3 เจ้าทำงานบนฐานที่ปลอดภัยและสอดคล้องกับการตัดสินใจทั้ง 5 ข้อ

#### ขอบเขตงาน (Tasks Checklist)
1. **Database Migration (`lib/database/social_auth_foundation_migration.sql`)**
   - [ ] ปรับตาราง `public.users`:
     - เปลี่ยนคอลัมน์ `email` ให้ยอมรับ `NULL` ได้ (`ALTER COLUMN email DROP NOT NULL`) และเปลี่ยน Constraint จาก `UNIQUE` ธรรมดาเป็น **Partial Unique Index** (`CREATE UNIQUE INDEX idx_users_email_unique ON public.users (lower(email)) WHERE email IS NOT NULL`)
     - สร้าง **Partial Unique Index** บน `phone` (`CREATE UNIQUE INDEX idx_users_phone_unique ON public.users (phone) WHERE phone IS NOT NULL AND phone <> ''`) เพื่อป้องกันเบอร์โทรซ้ำเมื่อบังคับกรอกใน `CompletePhonePage`
     - เพิ่มคอลัมน์ `is_synthetic_email BOOLEAN DEFAULT false` และ `last_login_provider VARCHAR(30)`
   - [ ] สร้างตาราง `public.user_social_identities`:
     - คอลัมน์: `id UUID PK`, `user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE`, `provider TEXT CHECK (provider IN ('google', 'line', 'facebook', 'apple'))`, `provider_user_id TEXT`, `provider_email TEXT`, `display_name TEXT`, `avatar_url TEXT`, `explicitly_linked BOOLEAN DEFAULT false`, `created_at`, `updated_at`
     - `UNIQUE(provider, provider_user_id)`
     - เปิด **RLS** ให้ผู้ใช้ดู/จัดการเฉพาะ `auth.uid() = user_id` และให้ `service_role` จัดการได้เต็มรูปแบบ (สอดคล้องกับ S-13)
   - [ ] ปรับปรุง Trigger `public.handle_new_user()` (จาก `database_schema_updated.sql`):
     - ตรวจสอบ `new.raw_user_meta_data->>'is_synthetic_email'` หรือโดเมน `@social.treelawzoo.local`: ถ้าเป็นอีเมลจำลอง ให้บันทึก `public.users.email = NULL` และ `is_synthetic_email = true`
     - สร้าง `username` ที่ไม่ซ้ำเสมอ (prefix จาก email/display name หรือ `user_<short_uuid>` พร้อมสุ่ม suffix หากชนใน `public.users`)
     - ดึง `full_name` จาก `raw_user_meta_data` (`full_name`, `name`, `displayName`) และ `avatar_url` (`avatar_url`, `picture`, `pictureUrl`)
     - **Auto-extract & Normalize เบอร์โทรศัพท์ (Best-effort):** หากมีค่า `new.phone` หรือ `raw_user_meta_data->>'phone'` / `'phone_number'` ให้ตัดช่องว่าง/ขีด (`-`, ` `, `()`) แปลง `+66` หรือ `66` (11 หลัก) → `0` + 9 หลัก แล้วตรวจว่าเป็นเบอร์มือถือไทย `^0[689]\d{8}$` **และยังไม่ซ้ำใน `public.users.phone`** — หากผ่านทั้งหมดให้บันทึกลง `public.users.phone` อัตโนมัติ (หากรูปแบบผิดหรือซ้ำ ให้เว้น `NULL` อย่างปลอดภัยโดยไม่ทำให้ Trigger ล้มเหลว เพื่อให้ `PostAuthHandler` ส่งต่อไปหน้า `CompletePhonePage`)
     - **Auto-assign กลุ่ม Default (`customer` / `ลูกค้า`)** ลงใน `user_group_members` และอัปเดต `user_group_id` ทันที เพื่อปิดช่องโหว่ Fail-Open Permission
     - ใช้ `ON CONFLICT (id) DO NOTHING` / อัปเดตเฉพาะข้อมูลที่ยังว่าง เพื่อไม่เขียนทับข้อมูลที่ผู้ใช้แก้ไขเองหรือกลุ่มสิทธิ์เดิม
   - [ ] สร้าง **Server-side RPC Functions**:
     - `complete_social_user_phone(p_phone TEXT)`: ตรวจสอบรูปแบบ `^0[689]\d{8}$`, ตรวจว่าไม่ซ้ำใน `public.users.phone` (และไม่ชน hardcoded admin mapping), อัปเดต `public.users.phone` และ `auth.users.raw_user_meta_data` ให้ครบใน transaction เดียว
     - `verify_social_login_allowed(p_provider TEXT)`: ตรวจสอบสำหรับ Google/Facebook (หลัง OAuth) ว่า:
       1. บัญชีมี `is_active = true` หรือไม่
       2. หากผู้ใช้อยู่ในกลุ่มสิทธิ์สูงกว่า `customer` (`staff` / `owner` / `admin` หรือ `sort_order` ระดับพนักงาน/แอดมิน) ต้องมีหลักฐานว่าเคยผูกบัญชีเองมาก่อน (`user_social_identities.explicitly_linked = true`) — ถ้าไม่เคยผูกมาก่อนให้คืน `ALLOWED = false, REASON = 'STAFF_MANUAL_LINK_REQUIRED'` เพื่อป้องกันการ Auto-Link ข้ามสิทธิ์
2. **อัปเกรด Auth Flow เป็น PKCE & ตรวจเช็ก Recovery Non-Regression**
   - [ ] เปลี่ยน `AuthFlowType.implicit` เป็น `AuthFlowType.pkce` ใน `lib/services/supabase_service.dart`
   - [ ] ตรวจสอบการทำงานร่วมกับ `AuthStateObserver` (`lib/auth_state_observer.dart`) ว่าลิงก์ Reset Password (`?code=UUID&type=recovery`) และ OTP 6 หลัก ยังนำทางไป `ResetPasswordPage` ได้ปกติ
3. **ตั้งค่า Deep Link (Android) และ Web Redirect**
   - [ ] Android (`android/app/src/main/AndroidManifest.xml`): เพิ่ม `<intent-filter>` สำหรับ `com.treelawzoo.app://login-callback` และ `<queries>` สำหรับ Browser / Chrome Custom Tabs / แอป LINE
   - [ ] Supabase Dashboard: เพิ่ม `com.treelawzoo.app://login-callback` และ Web Callback URLs ลงใน Allowed Redirect URLs
   - *(หมายเหตุ: การตั้งค่า `Info.plist` / `AppDelegate.swift` สำหรับ iOS เลื่อนไปทำใน Phase 7 ตามคำตัดสินใจ)*
4. **ออกแบบ Centralized Auth, Phone Gate & Avatar Helpers**
   - [ ] สร้างโครงสร้าง `SocialAuthService` (`lib/services/social_auth_service.dart`) เป็น Facade กลางสำหรับ Google / LINE / Facebook และเก็บ Pending Return Route (`returnToMenu`, `returnToBooking`, `returnToRoomBooking`) ลง `SharedPreferences` ก่อนยิง OAuth
   - [ ] สร้าง `PostAuthHandler` ที่ทำงานทั้ง **หลังล็อกอิน** และใน **Startup / `AuthStateObserver`** (ป้องกัน Bypass Phone Gate เมื่อปิดเปิดแอป/รีเฟรช Web):
     1. เรียก `verify_social_login_allowed(provider)` → หาก `is_active == false` หรือ `STAFF_MANUAL_LINK_REQUIRED` ให้ `signOut()` ทันทีและแจ้งข้อความภาษาไทย
     2. ตรวจสอบ `public.users.phone` → **หากว่าง/NULL** ให้นำทางไป `CompletePhonePage` พร้อมส่ง Pending Return Route ต่อ (ไม่ให้เข้า `MyHomePage` จนกว่าจะบันทึกเบอร์สำเร็จ) — **ข้าม `CompletePhonePage` อัตโนมัติใน 3 กรณี:**
        - Auto-extract & normalize เบอร์โทรจาก Provider/Auth metadata สำเร็จ (ถูกต้องและไม่ซ้ำ)
        - Auto-Link เข้าบัญชีลูกค้าเดิมที่มี `public.users.phone` อยู่แล้ว
        - Returning Social User ที่เคยผ่าน `CompletePhonePage` แล้ว
     3. เรียก `PermissionService.loadPermissions(forceRefresh: true)`
     4. ดึง Pending Return Route แล้วนำทางไปยังหน้าเป้าหมาย (`isGuestMode: false`)
   - [ ] แก้ `PermissionService` (`lib/services/permission_service.dart`) ปิดช่องโหว่ Fail-Open (หาก `groupIds.isEmpty` ให้จำกัดเป็นสิทธิ์ Customer/Guest เท่านั้น ห้ามคืน `true` ทุกหน้า)
   - [ ] แก้ `MyHomePage` (`lib/main.dart`) ให้ดึง `Supabase.instance.client.auth.currentUser` แบบ reactive แทนการ cache เป็น `final` ครั้งเดียวเมื่อสร้าง State
   - [ ] แก้ `_getOptimizedAvatarUrl()` ใน `lib/pages/user_profile_page.dart` และ `lib/widgets/home_avatar.dart` ให้เติม Supabase Image Transformation parameters **เฉพาะ URL ที่มาจาก Supabase Storage เท่านั้น** ไม่เติมให้ URL ภายนอก (Google / LINE / Facebook)

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `lib/database/social_auth_foundation_migration.sql` (ไฟล์ใหม่)
- `lib/services/supabase_service.dart`
- `lib/auth_state_observer.dart`
- `lib/services/permission_service.dart`
- `lib/services/social_auth_service.dart` (ไฟล์ใหม่)
- `lib/main.dart`, `lib/pages/user_profile_page.dart`, `lib/widgets/home_avatar.dart`
- `android/app/src/main/AndroidManifest.xml`

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] User จำลองที่ไม่มี email (`is_synthetic_email = true`) สร้างใน `public.users` (`email = NULL`) + สุ่ม `username` ไม่ซ้ำ + ได้กลุ่ม `customer` อัตโนมัติ
- [ ] RPC `complete_social_user_phone` บันทึกเบอร์ 10 หลักได้และปฏิเสธเบอร์ซ้ำ/ผิดรูปแบบจากฝั่ง server
- [ ] RPC `verify_social_login_allowed` ปฏิเสธบัญชีที่ถูกระงับ (`is_active = false`) และปฏิเสธบัญชี `staff`/`admin` ที่ยังไม่ได้ผูก Social แบบ manual
- [ ] ทดสอบ auto-normalize เบอร์จาก metadata (`+6681-234-5678` → `0812345678`): ถ้าถูกต้องและไม่ซ้ำ → บันทึกและข้าม `CompletePhonePage`; ถ้าผิดรูปแบบหรือซ้ำ → เว้น `NULL` ไม่ crash และส่งเข้า `CompletePhonePage`
- [ ] Android deep link `com.treelawzoo.app://login-callback` เปิดกลับมาที่แอปได้ และ Password Recovery (OTP 6 หลัก + Recovery Link) ยังทำงานปกติหลังย้ายเป็น `pkce`
- [ ] รูปโปรไฟล์ external URL แสดงผลได้โดยไม่ถูกต่อ query string ของ Supabase

---

### Phase 2: Reuse & Extend Existing `LoginPage` UI, `CompletePhonePage` & Feature Flags

#### เป้าหมาย (Objective)
ต่อเติม UI ของ **`LoginPage` เดิม** ใน `lib/main.dart` (บรรทัด 1061–1548) ให้รองรับปุ่ม Google, LINE และ Facebook อย่างกลมกลืน, ซ่อนปุ่ม Social บน iOS ชั่วคราวด้วย Flag, และสร้างหน้า **`CompletePhonePage`** เพื่อบังคับกรอกเบอร์โทรศัพท์ก่อนเข้าใช้งานแอป

#### ขอบเขตงาน (Tasks Checklist)
1. **ออกแบบ Component แยกสำหรับปุ่ม Social Login**
   - [ ] สร้าง `lib/widgets/social_login_buttons.dart` แยกจาก `lib/main.dart`
   - [ ] ปฏิบัติตาม Brand Guidelines ของแต่ละแพลตฟอร์ม:
     - **Google:** ปุ่มพื้นขาว ขอบเทา โลโก้ G 4 สี ข้อความ "ดำเนินการต่อด้วย Google"
     - **LINE:** ปุ่มสี `#06C755` โลโก้ LINE สีขาว ข้อความ "ดำเนินการต่อด้วย LINE"
     - **Facebook:** ปุ่มสี `#1877F2` โลโก้ `f` สีขาว ข้อความ "ดำเนินการต่อด้วย Facebook"
   - [ ] ใช้เวกเตอร์/Asset icon มาตรฐาน (`assets/images/social/`)
2. **Feature Flags แยกตาม Provider และแพลตฟอร์ม iOS**
   - [ ] กำหนด Feature Flags (อ่านจาก `--dart-define` / `config.env`):
     - `ENABLE_GOOGLE_LOGIN` (เปิดใน Phase 3)
     - `ENABLE_LINE_LOGIN` (เปิดใน Phase 4)
     - `ENABLE_FACEBOOK_LOGIN` (เปิดใน Phase 5)
     - `ENABLE_IOS_SOCIAL_LOGIN` (ตั้งค่า default เป็น **`false`** — เมื่อรันบน iOS (`!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS`) ให้ซ่อนปุ่ม Social Login ทั้งหมดจนถึง Phase 7)
   - [ ] หากไม่มีปุ่ม Social ใดเปิดแสดงบนแพลตฟอร์มนั้น ให้ซ่อนเส้นแบ่ง "หรือเข้าสู่ระบบด้วย" โดยอัตโนมัติ (หน้าจอบน iOS จะแสดงเหมือน `LoginPage` เดิม 100%)
3. **ต่อเติม `LoginPage` เดิมใน `lib/main.dart`**
   - [ ] วางตำแหน่งปุ่ม Social Login ภายใน Card สีขาวเดิมของ `LoginPage` ใต้ปุ่ม "เข้าสู่ระบบ" (คั่นด้วย Divider `──── หรือเข้าสู่ระบบด้วย ────`) เหนือลิงก์ "สมัครสมาชิก" และ "ลืมรหัสผ่าน !"
   - [ ] คงความสามารถการกดล็อกอินด้วย Email / เบอร์โทร / Username, ปุ่มกลับ (`arrow_back` ไป `MyHomePage(isGuestMode: true)`), และตัวแปร `returnToMenu`, `returnToBooking`, `returnToRoomBooking` ไว้เหมือนเดิมทุกประการ
   - [ ] เพิ่ม State จัดการ Loading แยกรายปุ่ม (`_activeSocialProvider`) และ Lock ปุ่มทั้งหมดระหว่างกำลัง Auth เพื่อป้องกันการกดซ้ำ
   - [ ] เพิ่ม `StreamSubscription<AuthState>` listener ใน `_LoginPageState` เพื่อดัก `AuthChangeEvent.signedIn` จาก OAuth Redirect แล้วส่งต่อให้ `PostAuthHandler`
   - [ ] เพิ่มตัวแปลง Error ภาษาไทยที่เป็นมิตร (เช่น กดยกเลิก, เน็ตหลุด, บัญชีถูกระงับ, บัญชีพนักงานต้องผูกเองในโปรไฟล์)
4. **สร้างหน้าบังคับกรอกเบอร์โทรศัพท์ (`lib/pages/complete_phone_page.dart`)**
   - [ ] ออกแบบ UI สอดคล้องกับธีม Gradient ของ `LoginPage` / `RegisterPage`:
     - ช่องกรอกเบอร์โทรศัพท์ 10 หลัก (เฉพาะตัวเลข, ตรวจรูปแบบไทย `^0[689]\d{8}$` แบบเดียวกับ `RegisterPage`)
     - แสดงข้อความอธิบายชัดเจนว่าใช้สำหรับติดตามคิว / ติดต่อยืนยันการจองโต๊ะและที่พัก
     - ปุ่ม **"ยืนยันเบอร์โทรศัพท์และเข้าใช้งาน"** → เรียก RPC `complete_social_user_phone(p_phone)` → แสดง error ภาษาไทยทันทีถ้าเบอร์ซ้ำ
     - ล็อคการกดย้อนกลับด้วย `PopScope(canPop: false)` เพื่อไม่ให้ข้ามหน้านี้ได้
     - มีปุ่ม **"ยกเลิกและออกจากระบบ"** → เรียก `SupabaseService.signOut()` + SDK sign-out แล้วพากลับไป `MyHomePage(isGuestMode: true)`
     - เมื่อบันทึกสำเร็จ ส่งต่อไปยังหน้าที่ค้างไว้ (`returnToMenu` / `returnToBooking` / `returnToRoomBooking` / `MyHomePage(isGuestMode: false)`)

#### ภาพร่าง UI ของ `LoginPage` เดิม และ `CompletePhonePage`

```text
[1] LoginPage เดิม (บน Android & Web)               [2] CompletePhonePage (เมื่อ phone ว่าง)
+------------------------------------------+       +------------------------------------------+
|  <-            เข้าสู่ระบบ               |       |             ยืนยันเบอร์โทรศัพท์            |
|           TREE LAW ZOO valley            |       |   กรุณากรอกเบอร์โทรเพื่อรับการแจ้งเตือน     |
|                                          |       |   คิวและการจองโต๊ะ/ที่พัก ก่อนเข้าใช้งาน    |
|  +------------------------------------+  |       |                                          |
|  | [ เบอร์โทร | อีเมล | ชื่อผู้ใช้ ]  |  |       |  +------------------------------------+  |
|  | [ รหัสผ่าน                      ]  |  |       |  | [ 08X-XXX-XXXX (10 หลัก)         ]  |  |
|  | [         เข้าสู่ระบบ            ]  |  |       |  | [ ข้อความแจ้งเตือน (เบอร์ซ้ำ/ผิด) ]  |  |
|  |                                    |  |       |  |                                    |  |
|  | ────── หรือเข้าสู่ระบบด้วย ──────   |  |       |  | [   ยืนยันเบอร์โทรและเข้าใช้งาน   ]  |  |
|  | [ (G) ดำเนินการต่อด้วย Google    ]  |  |       |  |                                    |  |
|  | [ (L) ดำเนินการต่อด้วย LINE      ]  |  |       |  |       [ ยกเลิกและออกจากระบบ ]       |  |
|  | [ (f) ดำเนินการต่อด้วย Facebook  ]  |  |       |  +------------------------------------+  |
|  |                                    |  |       +------------------------------------------+
|  |  หากยังไม่เคยลงทะเบียน กรุณา สมัครสมาชิก |
|  |            ลืมรหัสผ่าน !             |
|  +------------------------------------+  |
+------------------------------------------+
```

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `lib/main.dart` (`LoginPage`, `_LoginPageState`)
- `lib/widgets/social_login_buttons.dart` (ไฟล์ใหม่)
- `lib/pages/complete_phone_page.dart` (ไฟล์ใหม่)
- `assets/images/` และ `pubspec.yaml`

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] ฟอร์มล็อกอินเดิม (Email / Phone / Username / Register / Forgot Password) ทำงานได้เหมือนเดิม 100%
- [ ] บน iOS (เมื่อ `ENABLE_IOS_SOCIAL_LOGIN=false`) ปุ่ม Social Login และ Divider ถูกซ่อนทั้งหมด
- [ ] ผู้ใช้ใหม่ที่ยังไม่มี `phone` ไม่สามารถเข้า `MyHomePage(isGuestMode: false)` ได้ทั้งตอนล็อกอินครั้งแรกและตอนเปิดแอปใหม่ จนกว่าจะผ่าน `CompletePhonePage`

---

### Phase 3: Google Sign-In Integration (Android & Web — Provider 1)

#### เป้าหมาย (Objective)
เปิดใช้งานการลงชื่อเข้าใช้ด้วย **Google** บน `LoginPage` สำหรับ **Android** (Native Sign-In + `signInWithIdToken`) และ **Web** (`signInWithOAuth`)

#### ขอบเขตงาน (Tasks Checklist)
1. **ตั้งค่า Google Cloud Console & Supabase Dashboard**
   - [ ] สร้าง OAuth 2.0 Client IDs ใน Google Cloud Console:
     - **Web Application Client ID** (+ Client Secret สำหรับใส่ใน Supabase Dashboard และใช้เป็น `serverClientId` บน Android)
     - **Android Client ID** (Package name `com.treelawzoo.tree_law_zoo_valley` + SHA-1 / SHA-256 ทั้ง Debug, Release และ Google Play App Signing)
   - [ ] เปิดใช้งาน Google Provider ใน Supabase Dashboard → Authentication → Providers พร้อมกรอก Web Client ID & Secret
   - [ ] เพิ่มตัวแปร `GOOGLE_WEB_CLIENT_ID` ลงใน `.env.example` (และค่าจริงใน `config.env` / `--dart-define` เท่านั้น ห้าม commit Secret)
2. **ตั้งค่า Flutter SDK & Android**
   - [ ] เพิ่ม package `google_sign_in` ใน `pubspec.yaml`
   - [ ] ตรวจสอบ `android/app/build.gradle.kts` (`minSdk = 30`) และ ProGuard/R8 rules สำหรับ release build
3. **เชื่อมต่อ Flow การล็อกอิน, Phone Gate & ออกจากระบบ**
   - [ ] **Android:** เรียก Native Google Sign-In พร้อม random `nonce` (ส่ง SHA-256 hash ของ nonce ให้ Google และส่ง raw `nonce` ให้ Supabase) → เรียก `Supabase.instance.client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: ..., accessToken: ..., nonce: ...)`
   - [ ] **Web:** บันทึก Pending Return Route → เรียก `Supabase.instance.client.auth.signInWithOAuth(OAuthProvider.google, redirectTo: ...)`
   - [ ] ส่งผลลัพธ์เข้า `PostAuthHandler`:
     - หากตรงกับอีเมลพนักงาน/แอดมินที่ยังไม่เคยผูกเอง → `signOut()` ทันทีและแจ้งให้ผูกใน `UserProfilePage`
     - หากเป็นผู้ใช้ใหม่/ยังไม่มีเบอร์โทร → พาไป `CompletePhonePage` → บันทึกเบอร์ → เข้า `MyHomePage(isGuestMode: false)` หรือหน้าที่ค้างไว้
   - [ ] อัปเดต `_logout()` ใน `lib/main.dart` ให้เรียก `GoogleSignIn.signOut()` ร่วมด้วย เพื่อให้เลือกบัญชี Google ใหม่ได้ในการล็อกอินครั้งถัดไป
   - [ ] เปิด `ENABLE_GOOGLE_LOGIN=true` (บน Android และ Web; iOS ยังซ่อนตาม Flag)

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `pubspec.yaml`
- `lib/services/social_auth_service.dart`
- `lib/main.dart` (`_logout()`)
- `.env.example`
- `android/app/build.gradle.kts`

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] ผู้ใช้ใหม่บน Android / Web ล็อกอินด้วย Google → สร้าง `public.users` + กลุ่ม `customer` → ผ่าน `CompletePhonePage` → เข้าสู่ `MyHomePage(isGuestMode: false)` หรือกลับหน้า `returnTo*`
- [ ] ผู้ใช้เดิมที่กรอกเบอร์โทรไว้แล้วล็อกอินซ้ำ → ข้าม `CompletePhonePage` และเข้าใช้งานได้ทันที
- [ ] กดยกเลิกกลางคัน (User Cancelled) → กลับสู่ `LoginPage` โดยไม่ค้าง Loading
- [ ] กดออกจากระบบแล้วกด Google ซ้ำ → สามารถเลือกบัญชี Google อื่นได้

#### ข้อควรระวัง (Pitfalls)
- บน Android error `ApiException: 10` เกือบทั้งหมดเกิดจาก **SHA-1 ไม่ตรง** หรือลืมใส่ `serverClientId` (ต้องใช้ **Web** Client ID ไม่ใช่ Android Client ID)
- อย่าลืมใส่ SHA-1 ของ **Google Play App Signing** เมื่ออัปโหลดขึ้น Play Console
- *(Optional Future Enhancement)* หากต้องการให้ Google ดึงเบอร์โทรจากบัญชี Google อัตโนมัติ สามารถขอ Sensitive Scope `https://www.googleapis.com/auth/user.phonenumbers.read` และเรียก Google People API (`people.get` `personFields=phoneNumbers`) หลังได้ Google `accessToken` แล้วส่งเข้าตัว normalize/save เดียวกัน — แต่ต้องผ่าน **Google OAuth App Verification** (แนะนำเปิดใน Phase 3 ด้วยมาตรฐาน `openid`, `email`, `profile` ก่อนเพื่อให้ปล่อยใช้งานได้เร็ว)

---

### Phase 4: LINE Login Integration (Android & Web — Provider 2)

#### เป้าหมาย (Objective)
เปิดใช้งานการลงชื่อเข้าใช้ด้วย **LINE** บน `LoginPage` ด้วย **`flutter_line_sdk` บน Android** และ **OAuth 2.1 + PKCE บน Web** ผ่าน **Supabase Edge Function (`line-auth`)** โดยรองรับบัญชี LINE ที่ไม่มีอีเมลด้วย Synthetic Email และการบังคับนโยบายความปลอดภัยฝั่ง Server

#### ขอบเขตงาน (Tasks Checklist)
1. **ตั้งค่า LINE Developers Console**
   - [ ] สร้าง LINE Login Channel (ระบุ Android Package `com.treelawzoo.tree_law_zoo_valley` + SHA-1/Signature และ Web Callback URL)
   - [ ] เปิดสิทธิ์ **OpenID Connect** และยื่นขอ **Email address permission** ใน LINE Developers Console
   - [ ] ตั้งค่า `LINE_CHANNEL_ID` (Public) ใน `--dart-define`/`config.env` และเก็บ `LINE_CHANNEL_SECRET` ไว้ใน **Supabase Edge Function Secrets** เท่านั้น
2. **พัฒนา Supabase Edge Function (`supabase/functions/line-auth/index.ts`)**
   - [ ] รองรับทั้ง 2 รูปแบบจาก Client:
     - **Android Native Flow (`flutter_line_sdk`):** รับ `idToken` (และ `accessToken` / `nonce`)
     - **Web OAuth PKCE Flow:** รับ `code`, `codeVerifier`, `redirectUri` แล้วแลก Token จาก `https://api.line.me/oauth2/v2.1/token` ฝั่ง Server
   - [ ] Verify LINE ID Token ผ่าน `https://api.line.me/oauth2/v2.1/verify` (ตรวจ `aud == LINE_CHANNEL_ID`, `exp`, `iss`, และ `nonce`)
   - [ ] ค้นหาหรือสร้างผู้ใช้ใน Supabase Auth (`auth.admin`):
     1. ค้นหาใน `public.user_social_identities` ด้วย `(provider = 'line', provider_user_id = lineSub)` ก่อนเสมอ
     2. หากยังไม่เคยผูก และ LINE ส่ง `email` ที่ยืนยันแล้วมา → ตรวจสอบกลุ่มสิทธิ์ของบัญชีที่มีอีเมลตรงกัน:
        - **ถ้าเป็นกลุ่ม `staff` / `owner` / `admin`:** ปฏิเสธทันที (`403 STAFF_MANUAL_LINK_REQUIRED`) ห้าม Auto-Link
        - **ถ้าเป็นกลุ่ม `customer`:** อนุญาตให้ Auto-Link และบันทึกแถวใน `public.user_social_identities`
     3. หากเป็นผู้ใช้ใหม่:
        - **กรณีไม่มี Email:** สร้าง user ด้วย **Synthetic Email** (`line_<sha256_prefix>@social.treelawzoo.local`) พร้อม `user_metadata: { is_synthetic_email: true, ... }` (Trigger `handle_new_user()` จะตั้ง `public.users.email = NULL` และ `is_synthetic_email = true`)
        - **กรณีมี Email:** สร้าง user ด้วยอีเมลจริงจาก LINE และตั้ง `is_synthetic_email = false`
        - บันทึก `public.user_social_identities`
   - [ ] ตรวจสอบ `public.users.is_active` ใน Edge Function ก่อนออก Session (ถ้าถูกระงับคืน `403 USER_DISABLED`)
   - [ ] ออก Supabase Session ให้ Client (`access_token` และ `refresh_token`)
3. **เชื่อมต่อ Flutter Client (`flutter_line_sdk` บน Android + Web PKCE)**
   - [ ] เพิ่ม package `flutter_line_sdk` ใน `pubspec.yaml`
   - [ ] ตั้งค่า **Android (`AndroidManifest.xml`):** ตรวจ `<queries>` และ scheme ที่ `flutter_line_sdk` ต้องการสำหรับสลับเข้าแอป LINE
   - [ ] **Web:** สร้าง Authorization URL (`https://access.line.me/oauth2/v2.1/authorize`) พร้อม `state` + `code_challenge` (PKCE S256) เก็บ `state` และ `code_verifier` ไว้ชั่วคราว แล้วส่งให้ `line-auth` หลัง Redirect กลับมาที่แอป
   - [ ] นำ Session ที่ได้มาเรียก `Supabase.instance.client.auth.setSession(refreshToken)` → ส่งต่อให้ `PostAuthHandler` (และเข้าสู่ `CompletePhonePage` หากยังไม่มีเบอร์โทร)
   - [ ] อัปเดต `_logout()` ให้เรียก `LineSDK.instance.logout()` เมื่อใช้ LINE
   - [ ] เปิด `ENABLE_LINE_LOGIN=true` (บน Android และ Web)

#### Sequence Diagram การยืนยันตัวตนผ่าน LINE

```mermaid
sequenceDiagram
    participant App as Flutter App (Android / Web)
    participant LINE as LINE App / OAuth 2.1
    participant EF as Edge Function (line-auth)
    participant DB as Supabase Auth & DB

    App->>LINE: Login (scopes: profile, openid, email + nonce)
    LINE-->>App: idToken (Android SDK) / auth code (Web PKCE)
    App->>EF: POST /functions/v1/line-auth
    EF->>LINE: POST /oauth2/v2.1/verify (id_token, client_id, nonce)
    LINE-->>EF: Verified claims (sub, name, picture, email?)
    EF->>DB: Lookup user_social_identities (provider='line', sub)
    alt Email matches existing Staff/Admin
        EF-->>App: 403 STAFF_MANUAL_LINK_REQUIRED (Block Auto-Link)
    else New LINE User (No Email -> Synthetic Email)
        EF->>DB: admin.createUser(is_synthetic_email) + user_social_identities
        DB-->>DB: handle_new_user() -> public.users(email=NULL) + customer group
    end
    EF->>DB: Check users.is_active & issue Supabase session tokens
    EF-->>App: Return access_token & refresh_token
    App->>DB: auth.setSession(refresh_token)
    App->>App: PostAuthHandler -> CompletePhonePage (if phone empty) -> Home
```

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `supabase/functions/line-auth/index.ts` (ไฟล์ใหม่)
- `pubspec.yaml` (`flutter_line_sdk`)
- `lib/services/social_auth_service.dart`
- `lib/main.dart` (`_logout()`)
- `android/app/src/main/AndroidManifest.xml`

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] Android ล็อกอินผ่าน `flutter_line_sdk` ได้ทั้งกรณีมีแอป LINE ในเครื่องและ fallback WebView/Browser
- [ ] Web ล็อกอินผ่าน LINE OAuth PKCE ได้สมบูรณ์และรักษา `returnTo*` ผ่าน `CompletePhonePage` ได้
- [ ] กรณีบัญชี LINE **ไม่มี Email** → สร้างบัญชีด้วย Synthetic Email ใน `auth.users` และ `public.users.email = NULL` ได้โดยไม่พัง
- [ ] กรณีอีเมล LINE ตรงกับบัญชี `staff`/`admin` ที่ยังไม่เคยผูก → ถูกปฏิเสธด้วย `403` จาก Edge Function
- [ ] Token ปลอม / `nonce` ไม่ตรง ถูกปฏิเสธ (`401`) และไม่มี `LINE_CHANNEL_SECRET` ในโค้ดฝั่งแอป

---

### Phase 5: Facebook Login Integration (Android & Web — Provider 3)

#### เป้าหมาย (Objective)
เปิดใช้งานการลงชื่อเข้าใช้ด้วย **Facebook** บน `LoginPage` สำหรับ **Android และ Web** ด้วย **`signInWithOAuth(OAuthProvider.facebook)`** ผ่าน System Browser พร้อม Edge Function รองรับ **Meta Data Deletion Callback**

#### ขอบเขตงาน (Tasks Checklist)
1. **ตั้งค่า Meta for Developers & Supabase Dashboard**
   - [ ] ตั้งค่า Facebook Login ใน Meta App:
     - Valid OAuth Redirect URIs: `https://<project-ref>.supabase.co/auth/v1/callback`
     - Permissions: `public_profile`, `email` (ยื่น **App Review** เพื่อขอ Advance Access ก่อนสลับเป็น Live Mode)
   - [ ] เปิดใช้งาน Facebook Provider ใน Supabase Dashboard (กรอก App ID & App Secret)
2. **สร้าง Meta Data Deletion Callback (`supabase/functions/facebook-data-deletion/index.ts`)**
   - [ ] Meta บังคับให้แอปที่เปิด Live Mode ต้องมี **Data Deletion Request URL**
   - [ ] พัฒนา Edge Function รับ `signed_request` จาก Meta → ตรวจสอบ HMAC-SHA256 ด้วย `FACEBOOK_APP_SECRET` (เก็บใน Supabase Secrets) → ลบ/Anonymize ข้อมูลการเชื่อมต่อใน `user_social_identities` → คืน JSON `{ url, confirmation_code }` ตามสเปกของ Meta
3. **เชื่อมต่อ Flutter Client (`signInWithOAuth`)**
   - [ ] ใช้ `Supabase.instance.client.auth.signInWithOAuth(OAuthProvider.facebook, redirectTo: ..., scopes: 'public_profile email')` ผ่าน Chrome Custom Tabs (Android) และ Redirect (Web)
     - *ข้อดีตามแนวทางที่เลือก:* ไม่ต้องลง `flutter_facebook_auth`, ไม่ต้องใส่ Facebook Client Token/Secret ในแอป, และลดภาระดูแล SDK
   - [ ] รองรับกรณีบัญชี Facebook สมัครด้วยเบอร์โทรศัพท์ (ไม่มี `email` จาก Meta):
     - หาก Supabase คืน user ที่ไม่มีอีเมลหรือไม่มี `public.users.email` ให้ `handle_new_user()` จัดการให้รองรับ `NULL` + `CompletePhonePage` บังคับเก็บเบอร์โทรไทยก่อนเข้าใช้งาน
   - [ ] ทดสอบด้วย Meta Test Users ใน Development Mode ก่อนยื่น **App Review** และสลับเป็น **Live Mode**
   - [ ] เปิด `ENABLE_FACEBOOK_LOGIN=true` (บน Android และ Web)

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `supabase/functions/facebook-data-deletion/index.ts` (ไฟล์ใหม่)
- `lib/services/social_auth_service.dart`
- `android/app/src/main/AndroidManifest.xml` (ใช้ Deep Link จาก Phase 1)

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] ล็อกอินด้วย Facebook สำเร็จทั้ง Android และ Web (ทั้งกรณีมีและไม่มี Email) และบังคับผ่าน `CompletePhonePage` สำหรับผู้ใช้ใหม่
- [ ] บัญชี `staff`/`admin` ที่อีเมลตรงกับ Facebook โดยไม่เคยผูกเอง ถูก `PostAuthHandler` บล็อกและ `signOut()` ทันที
- [ ] Meta Data Deletion Callback Endpoint ทดสอบจำลอง `signed_request` ผ่านและคืน `confirmation_code` ถูกต้อง
- [ ] กด Cancel บนหน้า Facebook Consent → กลับหน้า `LoginPage` อย่างปลอดภัยโดยไม่ค้าง Loading

---

### Phase 6: Account Linking, Profile UX, Security Hardening & Release Readiness

#### เป้าหมาย (Objective)
เพิ่มระบบผูก/ถอดบัญชี Social ในหน้าโปรไฟล์ (สำหรับทั้งลูกค้าและพนักงาน/แอดมิน), ปรับ UX ให้เหมาะกับ Social User ที่ไม่มีอีเมลหรือรหัสผ่าน, และตรวจสอบความปลอดภัยครบตามมาตรฐาน MASVS-L1 ก่อนปล่อย Android & Web Production

#### ขอบเขตงาน (Tasks Checklist)
1. **ส่วน "บัญชีที่เชื่อมต่อ (Connected Accounts)" ใน `lib/pages/user_profile_page.dart`**
   - [ ] แสดงสถานะการเชื่อมต่อของ Google, LINE, Facebook (และ Email/Password)
   - [ ] ปุ่ม **เชื่อมต่อเพิ่ม (Link):**
     - Google / Facebook: ใช้ `auth.linkIdentity(...)` (พร้อมอัปเดต `user_social_identities.explicitly_linked = true`)
     - LINE: เรียก Edge Function `line-auth` ในโหมด `link` พร้อม `Authorization: Bearer <supabase_jwt>`
     - **หมายเหตุสำคัญสำหรับ Staff / Owner / Admin:** นี่คือช่องทางเดียวที่บัญชีพนักงานและแอดมินสามารถผูก Google / LINE / Facebook เข้ากับบัญชีของตนเองได้
   - [ ] ปุ่ม **ยกเลิกการเชื่อมต่อ (Unlink):** ป้องกันไม่ให้ปลดช่องทางล็อกอินสุดท้ายออก (ต้องเหลืออย่างน้อย 1 Identity หรือมี Email+Password)
2. **Profile UX สำหรับ Social Users (ไม่มีรหัสผ่าน / Synthetic Email)**
   - [ ] ปรับ `lib/pages/user_profile_page.dart`:
     - กรณี `is_synthetic_email == true` หรือ `email == null`: **ซ่อนอีเมลจำลอง** จากหน้าจอ แสดงเป็น "ยังไม่ได้ระบุอีเมล" และมีปุ่มให้เพิ่ม/ยืนยันอีเมลจริงได้ภายหลัง
     - ตรวจสอบกรณี Social user ยังไม่เคยตั้งรหัสผ่าน: เปลี่ยนปุ่ม "เปลี่ยนรหัสผ่าน" เป็น "ตั้งรหัสผ่านเข้าใช้งาน"
   - [ ] ปรับ `lib/widgets/change_password_dialog.dart`:
     - ถ้าผู้ใช้ไม่เคยตั้งรหัสผ่าน (login ผ่าน Social อย่างเดียว) ให้ซ่อนช่อง "รหัสผ่านปัจจุบัน" และใช้ `auth.updateUser(UserAttributes(password: ...))`
   - [ ] ปรับ `lib/widgets/forgot_password_dialog.dart`:
     - ป้องกันไม่ให้ผู้ใช้กรอกหรือส่ง OTP ไปยัง Synthetic Email (`@social.treelawzoo.local`)
3. **ความเข้ากันได้กับระบบ POS / Staff (`SessionGuard`)**
   - [ ] ตรวจสอบการทำงานของ `SessionGuard` (`lib/widgets/session_guard.dart`) สำหรับพนักงาน/ผู้จัดการที่ผูก Social Login แล้ว (การล็อคหน้าจอ 15 นาทีและปลดด้วย Manager PIN ยังคงทำงานได้ตามปกติเพราะอ้างอิง `currentUser.id`)
4. **Security Hardening & Quality Gates (Android & Web Release)**
   - [ ] รัน `lib/database/s13_rls_audit.sql` และตรวจ RLS ของ `public.users`, `public.user_social_identities`, `user_group_members`
   - [ ] ตรวจสอบความสอดคล้องกับ `docs/MASVS_L1_CHECKLIST.md` (S-7, S-8, S-10, S-12, S-13)
   - [ ] รัน `gitleaks` (`.github/workflows/gitleaks.yml`) และ `flutter analyze` (`.github/workflows/ci.yml`) ให้ผ่าน 0 errors

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `lib/pages/user_profile_page.dart`
- `lib/widgets/change_password_dialog.dart`
- `lib/widgets/forgot_password_dialog.dart`
- `lib/widgets/session_guard.dart`
- `lib/database/s13_rls_audit.sql`
- `docs/MASVS_L1_CHECKLIST.md`

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] ผู้ใช้ผูก/ถอด Google, LINE, Facebook ใน `UserProfilePage` ได้ และไม่สามารถปลดช่องทางสุดท้ายออกได้
- [ ] บัญชีพนักงาน/แอดมินที่ผูก Social จากหน้าโปรไฟล์แล้ว สามารถล็อกอินด้วย Social นั้นได้ ส่วนบัญชีพนักงานที่ **ไม่เคยผูก** ยังคงถูกบล็อก Auto-Link
- [ ] Social User ที่ใช้ Synthetic Email ไม่เห็นอีเมลจำลองในโปรไฟล์ และสามารถเพิ่มอีเมลจริง + ตั้งรหัสผ่านได้
- [ ] `flutter analyze`, `gitleaks` และ RLS Audit ผ่าน 100% พร้อมปล่อย Android และ Web Production

---

### Phase 7 *(Deferred / Future)*: iOS Social Login Rollout & Sign in with Apple (App Store Guideline 4.8)

> **สถานะ:** เลื่อนไว้ทำภายหลังเมื่อพร้อมปล่อย Social Login บน iOS App Store (ระหว่าง Phase 3–6 ปุ่ม Social Login บน iOS จะถูกซ่อนด้วย `ENABLE_IOS_SOCIAL_LOGIN=false`)

#### เป้าหมาย (Objective)
เปิดใช้งาน Google, LINE และ Facebook บน iOS พร้อมเพิ่ม **Sign in with Apple** ตามข้อกำหนด App Store Review Guideline 4.8

#### ขอบเขตงาน (Tasks Checklist)
- [ ] **Sign in with Apple:** ตั้งค่า Apple Developer Service ID / Key, เปิด Apple Provider ใน Supabase Dashboard, เพิ่มปุ่ม Sign in with Apple บน iOS ตาม Human Interface Guidelines
- [ ] **Google on iOS:** สร้าง iOS OAuth Client ID, เพิ่ม `GIDClientID` และ Reversed Client ID ใน `ios/Runner/Info.plist`
- [ ] **LINE on iOS:** เพิ่ม `LSApplicationQueriesSchemes` (`lineauth2`) และ `line3rdp.$(PRODUCT_BUNDLE_IDENTIFIER)` ใน `ios/Runner/Info.plist` และตรวจการทำงานร่วมกับ `UIScene` lifecycle ใน `ios/Runner/AppDelegate.swift`
- [ ] **Deep Link on iOS:** เพิ่ม `CFBundleURLTypes` (`com.treelawzoo.app`) ใน `ios/Runner/Info.plist` สำหรับ Facebook OAuth & Callback
- [ ] ตั้งค่า `ENABLE_IOS_SOCIAL_LOGIN=true` และทดสอบครบทุก Provider บนเครื่อง iOS จริงก่อนส่ง App Store Review

---

## 5. แนวทางจัดการ Secrets และความปลอดภัย (MASVS-L1 Alignment)

| ข้อมูล / Key | ความลับ? | ตำแหน่งที่ต้องเก็บ | ห้ามเก็บไว้ที่ |
|---|:---:|---|---|
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | Public | `--dart-define` หรือ `config.env` (นอก Git) | Hardcode ใน `.dart` (S-7) |
| `ENABLE_GOOGLE_LOGIN`, `ENABLE_LINE_LOGIN`, `ENABLE_FACEBOOK_LOGIN`, `ENABLE_IOS_SOCIAL_LOGIN` | Public | `--dart-define` / `config.env` | — |
| `GOOGLE_WEB_CLIENT_ID` | Public | `--dart-define` / `config.env` | — |
| `GOOGLE_WEB_CLIENT_SECRET` | **Secret** | **Supabase Dashboard** เท่านั้น | โค้ด Flutter, `config.env`, `.env.example`, Git |
| `LINE_CHANNEL_ID` | Public | `--dart-define` / `config.env` | — |
| `LINE_CHANNEL_SECRET` | **Secret** | **Supabase Edge Function Secrets** (`LINE_CHANNEL_SECRET`) | โค้ด Flutter, `config.env`, `.env.example`, Git |
| `FACEBOOK_APP_ID` | Public | Supabase Dashboard / `--dart-define` (ถ้าใช้) | — |
| `FACEBOOK_APP_SECRET` | **Secret** | **Supabase Dashboard** & **Supabase Secrets** (`FACEBOOK_APP_SECRET`) | โค้ด Flutter, `config.env`, `.env.example`, Git |
| `SUPABASE_SERVICE_ROLE_KEY` | **Secret** | **Supabase Edge Function Runtime** (auto-injected) | โค้ด Flutter หรือเครื่อง Client เด็ดขาด |

---

## 6. ตารางทดสอบรวมก่อนขึ้น Production (Master Test Matrix)

### 6.1 ขอบเขต Active Release (Android & Web — Phase 3–6)

| กรณีทดสอบ (Scenario) | Google (Android / Web) | LINE (Android / Web) | Facebook (Android / Web) | ผลลัพธ์ที่คาดหวัง |
|---|:---:|:---:|:---:|---|
| 1. ผู้ใช้ใหม่ → **Mandatory Phone Gate** | [ ] | [ ] | [ ] | สร้าง `public.users` + กลุ่ม `customer` → บังคับเข้า `CompletePhonePage` → กรอกเบอร์ 10 หลัก → เข้า `MyHomePage(isGuestMode: false)` |
| 2. ปิดแอป/รีเฟรช Web ค้างที่ `CompletePhonePage` | [ ] | [ ] | [ ] | เปิดใหม่ยังติดอยู่ที่ `CompletePhonePage` ห้ามข้ามเข้าแอปจนกว่าจะกรอกเบอร์หรือออกจากระบบ |
| 3. กรอกเบอร์ซ้ำ / ผิดรูปแบบ / กดยกเลิกใน `CompletePhonePage` | [ ] | [ ] | [ ] | เบอร์ซ้ำ/ผิดแจ้งเตือนภาษาไทย, กด "ยกเลิกและออกจากระบบ" → `signOut()` กลับ Guest Mode |
| 4. ผู้ใช้เดิมที่มี `phone` แล้วกลับมาล็อกอินซ้ำ | [ ] | [ ] | [ ] | ข้าม `CompletePhonePage` และเข้าแอปด้วยสิทธิ์เดิมทันที |
| 4b. Auto-extract & Normalize เบอร์จาก metadata | [ ] | [ ] | [ ] | เบอร์จาก metadata ที่ถูกต้องและไม่ซ้ำ (`+668...` → `08...`) บันทึกและข้าม `CompletePhonePage`; เบอร์ผิดรูปแบบ/ซ้ำ ไม่ crash และส่งเข้า `CompletePhonePage` |
| 5. บัญชี Social **ไม่มี Email** (Synthetic Email) | N/A | [ ] | [ ] | สมัคร/ล็อกอินสำเร็จ, `public.users.email = NULL`, ซ่อนอีเมลจำลองในโปรไฟล์ & กัน `ForgotPasswordDialog` |
| 6. อีเมลตรงกับบัญชี `staff`/`owner`/`admin` ที่ไม่เคยผูก | [ ] | [ ] | [ ] | ถูกบล็อก Auto-Link (`signOut()` / `403`), แจ้งให้ล็อกอินเดิมแล้วผูกใน `UserProfilePage` |
| 7. บัญชีถูกปิดการใช้งาน (`is_active = false`) | [ ] | [ ] | [ ] | ถูก `signOut()` ทันที และแสดงข้อความบัญชีถูกระงับ |
| 8. เข้าจาก Guest Flow (`returnToMenu` / `Booking` / `RoomBooking`) | [ ] | [ ] | [ ] | หลังล็อกอิน (และผ่าน `CompletePhonePage` ถ้าเป็นผู้ใช้ใหม่) กลับไปหน้าที่ค้างไว้ใน User Mode |
| 9. บน iOS เมื่อ `ENABLE_IOS_SOCIAL_LOGIN=false` | [ ] | [ ] | [ ] | ซ่อนปุ่ม Social ทั้ง 3 ปุ่มและ Divider แสดงเฉพาะฟอร์มล็อกอินเดิม |
| 10. Regression: Email / Phone / Username Login & Password Recovery | [ ] | [ ] | [ ] | ใช้งานได้เหมือนเดิมทุกกรณีหลังเปลี่ยนเป็น `AuthFlowType.pkce` |
| 11. Link / Unlink Social ใน `UserProfilePage` (รวมถึง Staff) | [ ] | [ ] | [ ] | ผูกเพิ่ม/ถอดออกได้, ห้ามถอดช่องทางสุดท้าย, Staff ที่ผูกแล้วล็อกอินด้วย Social นั้นได้ |

### 6.2 ขอบเขต Deferred Release (Phase 7 — iOS + Sign in with Apple)
- [ ] เปิด `ENABLE_IOS_SOCIAL_LOGIN=true` บน iOS → แสดง Sign in with Apple ควบคู่ Google, LINE, Facebook
- [ ] ทดสอบ Google (`GIDClientID`), LINE (`lineauth2` + `UIScene`), Facebook (`ASWebAuthenticationSession`) และ Sign in with Apple ผ่านบนเครื่อง iOS จริงครบทุกกรณีในตาราง 6.1
