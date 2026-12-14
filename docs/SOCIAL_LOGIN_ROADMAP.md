# แผนการพัฒนาระบบลงชื่อเข้าใช้ผ่าน Social Login (Google, LINE และ Facebook)

> **สถานะเอกสาร:** แผนการดำเนินงานที่ยืนยันแนวทางแล้ว (Confirmed Architecture & Phased Plan — ยังไม่เริ่ม Implement) การตัดสินใจด้านผลิตภัณฑ์ยังคงเดิม แต่กลไกที่ระบุเป็น PoC หรือ Release Gate ยังไม่ได้พิสูจน์บน Supabase ของโครงการ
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
| **1. iOS & Apple Guideline 4.8** | **ซ่อนปุ่ม Social Login บน iOS ชั่วคราวด้วย Flag** (`ENABLE_IOS_SOCIAL_LOGIN=false`) เปิดใช้งาน **Android + Web** ก่อน | เลื่อน Config iOS Native สำหรับ Social และ **Sign in with Apple** ไป Phase 7 แต่ยังต้องตรวจ dependency และ build iOS เดิมใน Phase 3–6 เพราะการซ่อนปุ่มไม่ได้ตัด native plugin ออกจาก build |
| **2. บัญชี LINE / Facebook ที่ไม่มี Email** | **ใช้ Synthetic Email ใน `auth.users` + เก็บ `public.users.email = NULL`** (กรอกอีเมลจริงเพิ่มทีหลังได้ในโปรไฟล์) | ใช้ partial unique index, ซ่อนอีเมลจำลองและกัน Password Recovery; **Facebook Built-in ต้องพิสูจน์ว่าสามารถทำตามข้อกำหนดนี้ได้จริงก่อนเปิด Flag** ไม่สมมติว่า trigger ของ `public.users` สร้าง synthetic email ใน `auth.users` ได้ |
| **3. นโยบายรวมบัญชีเมื่อ Email ซ้ำ** | **Auto-Link เฉพาะกลุ่ม `customer` (เมื่อ Email Verified) — ห้าม Auto-Link กลุ่ม `staff` / `owner` / `admin`** | พนักงาน/ผู้บริหารต้องล็อกอินด้วยช่องทางเดิมและผูกเอง; LINE ตรวจฝั่ง Edge Function ส่วน Google/Facebook ต้องพิสูจน์การบังคับฝั่ง Auth/Server **ก่อนเปิด Provider** เพราะ RPC หรือ `PostAuthHandler` หลังได้ Session ป้องกัน Auto-Link และการเรียก API โดยตรงไม่ได้ |
| **4. Mobile SDK สำหรับ LINE & Facebook** | **LINE ใช้ Native SDK (`flutter_line_sdk`) + Web PKCE** / **Facebook ใช้ System Browser (`signInWithOAuth`)** | Android ใช้ `flutter_line_sdk` (สลับเข้าแอป LINE ทันที) ส่วน Facebook ใช้ Chrome Custom Tabs / Web Browser ลดปัญหา Limited Login / ATT และไม่ต้องฝัง Client Token ในแอป |
| **5. การเก็บเบอร์โทรศัพท์หลังสมัครครั้งแรก** | **บังคับกรอกเบอร์โทรศัพท์ไทย 10 หลัก (`^0[689]\d{8}$`) ก่อนเข้าใช้งานแอป** | สร้างหน้า `CompletePhonePage` (`PopScope(canPop: false)`) + RPC `complete_social_user_phone(p_phone)` + Partial Unique Index บน `public.users.phone`; บังคับตรวจทั้งใน `PostAuthHandler` และ `AuthStateObserver` / App Startup; **ระบบจะดึงและ normalize เบอร์โทรจาก Social/Auth metadata อัตโนมัติ (เช่น `+668...` → `08...`) หากถูกต้อง (`^0[689]\d{8}$`) และไม่ซ้ำ ให้บันทึกและข้าม `CompletePhonePage` ทันที** (แต่หากไม่มี/ไม่ถูกต้อง/ซ้ำ ให้เข้า `CompletePhonePage`) |

#### ขอบเขต Phone Gate และความเข้ากันได้กับบัญชีเดิม
- ใช้ Phone Gate กับการเข้าสู่ระบบ Social **ทุกกลุ่ม** รวม `staff` / `owner` / `admin` ที่ผูกบัญชีถูกต้องแล้ว ไม่มีข้อยกเว้นตามบทบาท; หากบัญชีมีเบอร์เดิมอยู่แล้ว ให้ข้ามหน้ากรอกตามแผนเดิม
- เพื่อคงพฤติกรรม Login เดิม บัญชีที่ใช้ Email / Phone / Username และ **ยังไม่เคยเริ่ม Social onboarding** ไม่ถูกบังคับกรอกเบอร์เพิ่มเพียงเพราะเปลี่ยนแผนนี้ แต่เมื่อเริ่ม Social onboarding แล้วและยังไม่ผ่าน Phone Gate ต้องยังถูกบังคับแม้ปิดแอป เปลี่ยน Provider หรือกลับมาใช้รหัสผ่าน
- สถานะ onboarding ที่ค้างต้องเก็บและบังคับจากแหล่งข้อมูลฝั่ง Server ที่ผู้ใช้แก้ไม่ได้ ไม่อาศัย `last_login_provider`, `raw_user_meta_data` หรือค่าที่ Client ส่งมาเป็นหลักฐาน และต้องป้องกันการล้างเบอร์ผ่าน Profile/API สำหรับบัญชีที่อยู่ภายใต้นโยบายนี้
- เบอร์ที่ normalize จาก metadata หรือกรอกเองเป็น **เบอร์ติดต่อที่ยังไม่ได้ยืนยันความเป็นเจ้าของ** การตรวจรูปแบบและความไม่ซ้ำไม่เท่ากับการยืนยันเบอร์; แผนนี้ไม่เพิ่ม OTP แต่ห้ามนำเบอร์ดังกล่าวไปเป็นหลักฐานยืนยันตัวตนหรือ Auto-Link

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
| DB Baseline | ไม่พบ `database_schema_updated.sql` ใน repo; ยังไม่ได้ยืนยัน schema, triggers และ policies บน Supabase จริง | ตรวจจาก Supabase ก่อนเขียน migration |
| iOS Build Baseline | Deployment target ใน Xcode เป็น iOS 13; การเพิ่ม plugin อาจกระทบ build แม้ปิดปุ่ม Social | `ios/Runner.xcodeproj/project.pbxproj`, `pubspec.yaml` |

### 1.4 ตารางสรุป Phase ทั้งหมด (Phase 0 – Phase 6 และ Phase 7 ที่เลื่อนไปอนาคต)

| Phase | ชื่อ Phase | เป้าหมายหลัก | สิ่งที่ส่งมอบ (Deliverables) | เงื่อนไขก่อนหน้า | เกณฑ์ผ่าน (Exit Gate) |
|:---:|---|---|---|---|---|
| **0** | Prerequisites, Developer Consoles & Compliance | เตรียมบัญชีนักพัฒนา, URLs, นโยบาย, Secrets และสำรวจ Supabase จริงแบบอ่านอย่างเดียว | App IDs / OAuth Clients, Callback URIs, Privacy/Terms/Data Deletion URLs, DB/RLS baseline | ไม่มี | URL/Scheme ครบและทราบ schema, policies, provider settings และข้อมูลชนกันก่อนออกแบบ migration |
| **1** | Core Auth, Deep Link & Database Foundation | ปรับ DB, ปิด Fail-Open ทั้ง Client/Server, พิสูจน์การบล็อก Auto-Link ข้ามสิทธิ์, ย้ายเป็น `pkce`, ตั้ง Phone Gate และ Deep Link | Migration, RLS/RBAC audit, PKCE, Android Deep Link, `SocialAuthService` + `PostAuthHandler`, แก้ avatar helper | Phase 0 | การตรวจสิทธิ์และสถานะบัญชีบังคับได้จริงเมื่อเรียก API ตรง, Phone Gate ไม่ข้ามได้, Recovery และ Login เดิมผ่าน regression |
| **2** | Reuse & Extend Existing `LoginPage` UI, `CompletePhonePage` & Feature Flags | ต่อเติมปุ่ม Social บน `LoginPage` เดิม (ซ่อนบน iOS ด้วย `ENABLE_IOS_SOCIAL_LOGIN=false`) และสร้างหน้าบังคับกรอกเบอร์โทร `CompletePhonePage` | `lib/widgets/social_login_buttons.dart`, `lib/pages/complete_phone_page.dart`, อัปเดต `LoginPage` ใน `lib/main.dart`, Error mapper ภาษาไทย | Phase 1 | Login เดิมทำงาน 100%, เปิด/ปิด Flag แยก Provider & iOS ได้, `CompletePhonePage` บล็อกการเข้าแอปจนกว่าจะมีเบอร์โทร |
| **3** | Google Sign-In Integration (Android & Web) | เปิด Google Login ทั้ง Android Native ID Token และ Web OAuth | Google Cloud OAuth IDs, Supabase Google Provider, Sign-in/out flow | Phase 2 + Server Security Gate | ทดสอบ nonce ตาม SDK ที่เลือก, บล็อก Auto-Link ข้ามสิทธิ์ฝั่ง Server และกลับ `returnTo*` ถูกต้อง |
| **4** | LINE Login Integration (Android & Web) | เปิด LINE Login ด้วย Native SDK, Web PKCE และ Edge Function | LINE Channel, `line-auth`, Session Bridge ที่ผ่าน PoC, Android SDK + Web PKCE | Phase 2 + Server Security Gate | ล็อกอินทั้งมี/ไม่มี email, ป้องกัน replay และบังคับนโยบายสิทธิ์ได้จริง รวม iOS build regression |
| **5** | Facebook Login Integration (Android & Web) | เปิด Facebook Login ผ่าน System Browser พร้อม Data Deletion Callback | Meta App, การตั้งค่า no-email ที่พิสูจน์แล้ว, Data Deletion Function | Phase 2 + Server Security Gate | รองรับกรณีมี/ไม่มี email ตามการตัดสินใจข้อ 2 และบล็อก Auto-Link ข้ามสิทธิ์ได้ก่อนเปิด Flag |
| **6** | Account Linking, Profile UX, Security Hardening & Release Readiness | ผูก/ถอดบัญชี Social ในโปรไฟล์, แก้ Dialog รหัสผ่าน/อีเมลจำลอง, ทดสอบความแกร่งความปลอดภัยและปล่อย Android/Web | ส่วน "บัญชีที่เชื่อมต่อ" ใน `UserProfilePage`, อัปเดต `ChangePasswordDialog`/`ForgotPasswordDialog`, Test Matrix ครบ | Phase 3–5 | ผ่าน Test Matrix (Android & Web), `flutter analyze` + `gitleaks` + RLS Audit ผ่าน 100% |
| **7** | *(Deferred / Future)* iOS Social Login Rollout & Sign in with Apple | เปิดใช้ Social Login บน iOS พร้อม Sign in with Apple ตามข้อกำหนด App Store Guideline 4.8 | `Info.plist` URL schemes & `GIDClientID`, `AppDelegate.swift`, Sign in with Apple, เปิด `ENABLE_IOS_SOCIAL_LOGIN=true` | Phase 6 + Apple Developer Account | ผ่านทดสอบบนเครื่อง iOS จริงทุก Provider + Sign in with Apple และผ่านเกณฑ์ App Store Review |

---

## 2. วิเคราะห์ช่องว่างของระบบปัจจุบันก่อนเริ่มทำ (Codebase Gap Analysis)

จากการตรวจสอบซอร์สโค้ดจริงและแผนเดิม พบประเด็นต่อไปนี้ที่ต้องตรวจหรือแก้ก่อนเปิด Provider โดย **ยังไม่ได้เชื่อมต่อเพื่อตรวจฐานข้อมูลจริง**:

1. **Auth Flow ยังเป็น `implicit` (`lib/services/supabase_service.dart` บรรทัด 50–52)**
   - ปัจจุบัน `Supabase.initialize(...)` ตั้งค่า `authFlowType: AuthFlowType.implicit` ซึ่งไม่ปลอดภัยเท่า `PKCE` สำหรับ Mobile OAuth Redirect และส่งผลต่อ `signInWithOAuth`
   - **แนวทางแก้ไข:** เปลี่ยนเป็น `AuthFlowType.pkce` และทดสอบ regression กับ Password Recovery Flow ใน `lib/auth_state_observer.dart` และ `docs/SUPABASE_AUTH_RECOVERY_SETUP.md` (ทั้ง PKCE `?code=` และ OTP 6 หลัก)

2. **`MyApp` และ `LoginPage` ยังไม่รองรับ OAuth Callback / Web Redirect Reload / Phone Gate on Startup (`lib/main.dart` บรรทัด 74–79, 187, 1061–1299)**
   - `MyApp` เริ่มต้นที่ `MyHomePage(isGuestMode: true)` เสมอ และ `_MyHomePageState` เก็บ `final currentUser = Supabase.instance.client.auth.currentUser;` ไว้เพียงครั้งเดียวตอนสร้าง State
   - `_LoginPageState._login()` รองรับเฉพาะผลลัพธ์แบบ synchronous จาก `SupabaseService.signInWithEmail()` เท่านั้น ไม่มี `onAuthStateChange` listener สำหรับรับ Session ที่กลับมาจาก Browser OAuth
   - บน **Flutter Web** การทำ `signInWithOAuth` จะเปลี่ยนหน้าไปยัง Provider แล้ว Redirect กลับมาที่แอป (Reload ทั้งหน้า) ทำให้ state ของ `LoginPage` รวมถึงค่า `returnToMenu`, `returnToBooking`, `returnToRoomBooking` หายไป
   - หากผู้ใช้ปิดแอป/รีเฟรชหน้าเว็บกลางคันในจังหวะที่กำลังค้างอยู่ที่ `CompletePhonePage` (ยังไม่ได้กรอกเบอร์โทร) การเปิดแอปใหม่ต้องไม่ปล่อยให้ข้ามเข้าไปใช้งานใน User Mode
   - **แนวทางแก้ไข:** บันทึก Pending Return Route ลง `SharedPreferences` ก่อนยิง OAuth และให้ `PostAuthHandler` + `AuthStateObserver` / App Startup ตรวจสถานะ `is_active`, นโยบายสิทธิ์ และเบอร์โทรศัพท์ (`public.users.phone`) ทุกครั้งที่มี Session

3. **ต้องยืนยัน DB Trigger `handle_new_user()` และตาราง `public.users` จากฐานข้อมูลจริง**
   - แผนเดิมอ้าง `database_schema_updated.sql` แต่ไม่พบไฟล์นี้ใน repo จึงยังยืนยัน `NOT NULL` / `UNIQUE`, นิยาม Trigger, Index, RPC หรือ RLS ที่ใช้งานจริงไม่ได้
   - หาก schema จริงบังคับ `email NOT NULL` หรือสร้าง `username` จากส่วนหน้าอีเมลโดยไม่จัดการการชน Social User ที่ไม่มี email หรือมี prefix ซ้ำอาจสร้างไม่สำเร็จ
   - **แนวทางแก้ไข:** เก็บ schema/trigger/policy baseline แบบอ่านอย่างเดียว, ตรวจข้อมูลซ้ำและแผน rollback ก่อนสร้าง migration; จากนั้นรองรับ `email = NULL`, username ไม่ซ้ำ, เบอร์โทร และ avatar ตามข้อเท็จจริงของฐานข้อมูล

4. **ช่องโหว่ Fail-Open Permission สำหรับผู้ใช้ใหม่ & ความเสี่ยง Auto-Link ข้ามสิทธิ์ (`lib/services/permission_service.dart` บรรทัด 44–58, 109–113)**
   - ใน `PermissionService.loadPermissions()` หากผู้ใช้ใหม่ยังไม่มีแถวใน `user_group_members` (`groupIds.isEmpty`) ระบบจะล้าง cache เป็นเซตว่าง แต่ `canAccessPage()` / `canAccessPageSync()` คืนค่า `true` (เข้าได้ทุกหน้า)!
   - นอกจากนี้ Supabase Built-in OAuth (Google / Facebook) มีพฤติกรรม Auto-Link บัญชีที่มีอีเมล Verified ตรงกันโดยอัตโนมัติ ซึ่งหากไม่ป้องกัน จะเสี่ยงต่อบัญชีกลุ่ม `staff` / `owner` / `admin`
   - `canAccessTab` / `canAccessAction` ทั้ง async และ sync ก็มี Fail-Open; เมื่อโหลดสิทธิ์ผิดพลาดยังมีความเสี่ยงใช้ cache ของผู้ใช้ก่อนหน้า
   - **แนวทางแก้ไข:** กำหนดกลุ่ม customer แบบชัดเจน, ปิด Fail-Open ทุกระดับ และพิสูจน์การบังคับนโยบาย Auto-Link ที่ Auth/Server; `verify_social_login_allowed()` และ `PostAuthHandler` ใช้ประกอบ UX ไม่ใช่ security boundary

5. **การตรวจสอบสถานะถูกระงับบัญชี (`is_active == false`) ข้ามได้ผ่าน Social Login (`lib/services/supabase_service.dart` บรรทัด 71–85)**
   - ปัจจุบันการเช็ก `users.is_active == false` เพื่อเตะ `signOut()` ถูกเขียนไว้เฉพาะใน `SupabaseService.signInWithEmail()` เท่านั้น
   - **แนวทางแก้ไข:** ตรวจ `is_active` ที่ Server/RLS/RPC/Edge Function สำหรับข้อมูลและงานที่ต้องป้องกัน รวมถึง Session ที่ออกไปแล้ว; ใช้ `PostAuthHandler` และ `signOut()` เพื่อ UX เพิ่มเติม ไม่ถือเป็นการเพิกถอนสิทธิ์ API โดยลำพัง

6. **การโหลดรูปโปรไฟล์ภายนอก, อีเมลจำลอง และ Dialog เปลี่ยนรหัสผ่าน (`lib/pages/user_profile_page.dart` & `lib/widgets/change_password_dialog.dart`)**
   - `_getOptimizedAvatarUrl()` ใน `UserProfilePage` (บรรทัด 130–155) เติม query string ของ Supabase Image Transformation (`width=100&height=100&quality=70&format=jpeg`) ให้กับ URL ที่ขึ้นต้นด้วย `https://` **ทุกตัว** ทำให้ URL รูปจาก Google / LINE / Facebook เสีย
   - `home_avatar.dart` เวอร์ชันปัจจุบันไม่ได้ต่อ transformation parameters จึงไม่จำเป็นต้องแก้เพียงเพราะข้อบกพร่องนี้
   - `ChangePasswordDialog` บังคับให้กรอก "รหัสผ่านปัจจุบัน" (Social user ยังไม่มีรหัสผ่าน) และ `ForgotPasswordDialog` อาจรับอีเมลจำลอง (`@social.treelawzoo.local`) ถ้าไม่ซ่อน/กันไว้

7. **Login Lookup และ RLS Audit ยังต้องตรวจเพิ่มเติม**
   - `LoginPage` ค้น `users.email` จากเบอร์/username ก่อนล็อกอิน; หากพบแถวที่ `email = NULL` จะส่งค่า `NULL` เข้า `signInWithEmail`. หาก anon อ่านข้อมูล lookup ได้ อาจเปิดช่อง enumeration; ต้องตรวจ policies จริงก่อนสรุปผล
   - `s13_rls_audit.sql` ปัจจุบันกรองเฉพาะ `pos_%` และตรวจเพียงการเปิด RLS/มี policy ไม่ได้ตรวจความถูกต้องของ policy. `permissions_migration.sql` ใน repo เคยอนุญาต authenticated users แก้ tab/action permissions ได้; ยังไม่ทราบว่า policy ดังกล่าวถูกนำไปใช้หรือแก้ภายหลังบนฐานข้อมูลจริง

8. **Log และ Dependency ข้ามแพลตฟอร์ม**
   - `SupabaseService.signUpWithEmail()` มี `debugPrint` ของ access token; ต้องนำออกและตรวจไม่ให้มี token/OTP ใน log
   - `config.env` ถูกประกาศเป็น Flutter asset จึงอาจถูกดึงจากแอปหรือ Web build ได้ แม้ไม่ commit ใน Git; เก็บเฉพาะค่าที่เปิดเผยได้
   - `flutter_line_sdk` v3 ระบุขั้นต่ำ Flutter 3.44 / Dart 3.12 / iOS 15 ขณะที่โปรเจกต์มี iOS deployment target 13; ต้องเลือกเวอร์ชันที่เข้ากันได้และทดสอบ build iOS แม้ปุ่มถูกซ่อน

---

## 3. สถาปัตยกรรมภาพรวมและเปรียบเทียบ 3 Providers

### 3.1 ตารางเปรียบเทียบ Google, LINE และ Facebook (ตามแนวทางที่ตัดสินใจแล้ว)

| หัวข้อเปรียบเทียบ | Google (Phase 3) | LINE (Phase 4) | Facebook (Phase 5) |
|---|---|---|---|
| **แพลตฟอร์มเป้าหมาย (Phase 3–6)** | **Android + Web** *(ซ่อนบน iOS ด้วย Flag จนถึง Phase 7)* | **Android + Web** *(ซ่อนบน iOS ด้วย Flag จนถึง Phase 7)* | **Android + Web** *(ซ่อนบน iOS ด้วย Flag จนถึง Phase 7)* |
| **การรองรับใน Supabase Auth** | Built-in Provider | ไม่มี Built-in LINE; แผนนี้ใช้ **Edge Function `line-auth`** และประเมิน Custom OAuth/OIDC เป็นทางเลือกโดยไม่เปลี่ยนแนวทางที่ยืนยัน | Built-in Provider |
| **Flow บน Android** | Native `google_sign_in` → `signInWithIdToken` | **Native `flutter_line_sdk`** → `line-auth` → Session Bridge ที่ผ่าน PoC | **System Browser `signInWithOAuth(OAuthProvider.facebook)`** |
| **Flow บน Web** | `signInWithOAuth(OAuthProvider.google)` | **OAuth 2.1 + PKCE** → `line-auth` → Session Bridge ที่ผ่าน PoC | `signInWithOAuth(OAuthProvider.facebook)` |
| **กรณีไม่มี Email** | ปกติมี email; ตรวจ provider claims จริง | **Synthetic Email** ใน `auth.users` + `public.users.email = NULL` | เป้าหมายเดียวกับ LINE; ต้องพิสูจน์กับ Built-in Provider และ `email_optional` ก่อนเปิดใช้งาน |
| **นโยบายรวมบัญชี (Email ซ้ำ)** | Auto-Link เฉพาะ `customer` (ห้าม `staff`/`owner`/`admin`) | Auto-Link เฉพาะ `customer` เมื่อ Email Verified (ห้าม `staff`/`owner`/`admin`) | Auto-Link เฉพาะ `customer` (ห้าม `staff`/`owner`/`admin`) |
| **การดึงเบอร์โทรจาก Provider โดยตรง** | OIDC ปกติไม่ส่ง *(People API อาจต้องขอ Sensitive Scope และผ่าน Google Verification)* | LINE Login scopes ปกติไม่ส่ง; LINE Profile+ เป็นบริการ/สิทธิ์แยกนอกขอบเขตแผนนี้ | ไม่คาดหวังเบอร์โทรจาก Facebook Login ปกติ |
| **บังคับเบอร์โทรศัพท์ก่อนเข้าแอป** | บังคับผ่าน `CompletePhonePage` เฉพาะเมื่อ `public.users.phone` ว่าง *(ข้ามอัตโนมัติหากมีเบอร์เดิม หรือ auto-extract & normalize จาก metadata สำเร็จ)* | บังคับผ่าน `CompletePhonePage` เฉพาะเมื่อ `public.users.phone` ว่าง *(ข้ามอัตโนมัติหากมีเบอร์เดิม หรือ auto-extract & normalize จาก metadata สำเร็จ)* | บังคับผ่าน `CompletePhonePage` เฉพาะเมื่อ `public.users.phone` ว่าง *(ข้ามอัตโนมัติหากมีเบอร์เดิม หรือ auto-extract & normalize จาก metadata สำเร็จ)* |

Supabase มี Custom OAuth/OIDC Providers แล้ว แต่ยังไม่มี Built-in LINE Provider. ทางเลือก Custom Provider **ไม่ได้เปลี่ยน** การตัดสินใจใช้ LINE Native SDK + Edge Function ในแผนนี้: หากนำมาประเมิน ต้องพิสูจน์ LINE Web token/signature, email-optional, native login, นโยบาย staff และความเข้ากันได้ของ SDK ก่อน โดย `gotrue` ที่ล็อกอยู่ในโปรเจกต์เป็น `2.18.0` และใช้ `OAuthProvider` แบบ enum ซึ่งต้องตรวจความสามารถกับ API รุ่นใหม่ก่อนใช้งาน

### 3.2 แผนภาพสถาปัตยกรรม Auth Flow รวม (Unified Social Login Flow + Phone Gate)

แผนภาพแสดง **เป้าหมาย** ไม่ใช่หลักฐานว่ากลไก Server Security Gate หรือ LINE Session Bridge มีอยู่แล้ว; ต้องผ่าน PoC และ Exit Gate ก่อนเปิด Provider

```mermaid
flowchart TD
    A["LoginPage (lib/main.dart)"] -->|"Email / Phone / Username"| B["SupabaseService.signInWithEmail"]
    A -->|"Google Button (Android & Web)"| C["Android: google_sign_in -> signInWithIdToken / Web: signInWithOAuth"]
    A -->|"LINE Button (Android & Web)"| D["Android: flutter_line_sdk / Web: LINE OAuth PKCE"]
    A -->|"Facebook Button (Android & Web)"| E["Android & Web: signInWithOAuth (Facebook)"]

    D -->|"Token / PKCE Code"| F["Edge Function: line-auth (Check staff auto-link & is_active)"]
    F -->|"Verified Identity + Session Bridge ที่ผ่าน PoC"| G["Supabase Auth (auth.users)"]
    B --> G
    C --> G
    E --> G

    G -->|"AFTER INSERT Trigger"| H["handle_new_user()"]
    H -->|"1. Upsert public.users (email NULL if synthetic, unique username, avatar, auto-normalize phone if valid & unique)"| I["public.users"]
    H -->|"2. Assign default 'customer' group"| J["user_group_members"]

    G -->|"Auth event / Session"| S["Server Security Gate: active, identity policy, RLS/RPC"]
    S -->|"Denied; no unauthorized link or protected API access"| M["Reject + Show Error / signOut()"]
    S -->|"Allowed"| K["PostAuthHandler / Startup"]
    K --> N{"Phone Gate required and phone missing?"}
    N -->|"Yes"| O["CompletePhonePage (PopScope locked, 10-digit Thai Phone)"]
    N -->|"No"| P["PermissionService.loadPermissions(forceRefresh: true)"]
    O -->|"RPC: complete_social_user_phone()"| P["PermissionService.loadPermissions(forceRefresh: true)"]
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
- [ ] สำรวจ Supabase ใน environment ที่ได้รับอนุญาตแบบ **อ่านอย่างเดียว**: เก็บ schema-only baseline ของ `public.users`, `auth.users`, `auth.identities`, triggers/functions, constraints/indexes, grants/RLS policies และกลุ่มผู้ใช้จริง โดยไม่บันทึกข้อมูลส่วนบุคคลหรือ Secrets ลง repo
- [ ] ตรวจและรายงานการชนของ `lower(email)`, เบอร์ที่ normalize แล้ว, username, ค่าว่าง และกลุ่ม default ก่อนสร้าง index/trigger; จัดทำ backup, วิธีจัดการข้อมูลชน และ rollback ให้ตรวจทานก่อนดำเนินการจริง ห้ามลบหรือรวมบัญชีโดยอัตโนมัติ
- [ ] ตรวจรุ่น Supabase Auth/Flutter SDK และการตั้งค่า provider ที่ใช้งานจริง รวม Facebook `external_facebook_email_optional`; วาง PoC สำหรับ Security Gate, LINE Session Bridge และ Facebook ไม่มี email ตาม Phase 1, 4 และ 5 โดยยังไม่ถือว่าฟีเจอร์เหล่านี้ผ่านแล้ว

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- Supabase Dashboard → Authentication → URL Configuration (Site URL & Redirect URLs)
- `.env.example` (วางแผนชื่อตัวแปรล่วงหน้า)

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] Callback/Redirect URLs และ Android Package Name (`com.treelawzoo.tree_law_zoo_valley`) ตรงกันทุกแพลตฟอร์มและลงทะเบียนใน Supabase Dashboard เรียบร้อย
- [ ] มี URL นโยบายความเป็นส่วนตัวและเงื่อนไขการใช้งานที่เข้าถึงได้จริงผ่าน HTTPS
- [ ] มี DB/RLS baseline, รายงานข้อมูลชน, แผน backup/rollback และรายการข้อจำกัดของ Auth/SDK ที่ตรวจสอบได้ก่อนเริ่ม migration

---

### Phase 1: Core Auth, Deep Link & Database Foundation

#### เป้าหมาย (Objective)
วางรากฐานฐานข้อมูล, ป้องกันสิทธิ์ระดับ Server, อัปเกรดเป็น PKCE Auth Flow, ตั้งค่า Android Deep Link และสร้าง `PostAuthHandler` กลาง เพื่อให้ Social Login ทั้ง 3 เจ้าทำงานบนฐานที่ปลอดภัยและสอดคล้องกับการตัดสินใจทั้ง 5 ข้อ

#### ขอบเขตงาน (Tasks Checklist)
1. **Database Migration (`lib/database/social_auth_foundation_migration.sql`)**
   - [ ] ใช้ baseline จาก Phase 0 ตรวจชนิดคอลัมน์, constraint, trigger, function, RLS และข้อมูลซ้ำก่อนเขียน SQL; ทดสอบ migration/rollback บน staging และให้ผู้รับผิดชอบตรวจทานวิธีแก้ข้อมูลชนก่อนเปลี่ยนข้อมูลจริง
   - [ ] ปรับตาราง `public.users`:
     - หาก schema จริงยังไม่รองรับ ให้เปลี่ยน `email` เป็น nullable และใช้ **Partial Unique Index** บน `lower(email) WHERE email IS NOT NULL` หลังตรวจชนกันและ dependencies ของ constraint เดิม
     - สร้าง **Partial Unique Index** บน `phone WHERE phone IS NOT NULL AND phone <> ''` หลังตรวจเบอร์ดิบและเบอร์ที่ normalize แล้ว; กำหนดวิธีจัดการ `unique_violation` เมื่อมีคำขอพร้อมกัน
     - เพิ่ม `is_synthetic_email` และข้อมูลสถานะ Social onboarding ที่ Server ควบคุม; หากเก็บ `last_login_provider` ให้ใช้เพื่อแสดงผล/วิเคราะห์เท่านั้น ไม่ใช้เป็นหลักฐานสิทธิ์หรือ Provider ของ Session
   - [ ] สร้างตาราง `public.user_social_identities`:
     - คอลัมน์: `id UUID PK`, `user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE`, `provider TEXT CHECK (provider IN ('google', 'line', 'facebook', 'apple'))`, `provider_user_id TEXT`, `provider_email TEXT`, `display_name TEXT`, `avatar_url TEXT`, `explicitly_linked BOOLEAN DEFAULT false`, `created_at`, `updated_at`
     - `UNIQUE(provider, provider_user_id)`
     - เปิด **RLS** ให้อ่านข้อมูลของตนเองเท่าที่จำเป็น; ห้าม Client เขียน/แก้ `provider_user_id`, `user_id`, `explicitly_linked` หรือหลักฐานการผูกด้วยตนเอง ให้เฉพาะ Server ที่ตรวจสอบตัวตนและการผูกสำเร็จแล้วบันทึกได้
   - [ ] ปรับปรุง Trigger `public.handle_new_user()` ตามนิยามที่ตรวจจากฐานข้อมูลจริง:
     - แยก synthetic email ด้วยข้อมูล provisioning ที่เชื่อถือได้ฝั่ง Server และโดเมนที่สงวนไว้ ไม่เชื่อ `raw_user_meta_data->>'is_synthetic_email'` ที่ Client แก้ได้เพียงอย่างเดียว; เก็บ `public.users.email = NULL` และสถานะ synthetic ให้ตรงกัน
     - สร้าง `username` ที่ไม่ซ้ำเสมอ (prefix จาก email/display name หรือ `user_<short_uuid>` พร้อมสุ่ม suffix หากชนใน `public.users`)
     - ดึง `full_name` จาก `raw_user_meta_data` (`full_name`, `name`, `displayName`) และ `avatar_url` (`avatar_url`, `picture`, `pictureUrl`)
     - **Auto-extract & Normalize เบอร์โทรศัพท์ (Best-effort):** หากมีค่า `new.phone` หรือ `raw_user_meta_data->>'phone'` / `'phone_number'` ให้ตัดช่องว่าง/ขีด (`-`, ` `, `()`) แปลง `+66` หรือ `66` (11 หลัก) → `0` + 9 หลัก แล้วตรวจว่าเป็นเบอร์มือถือไทย `^0[689]\d{8}$` **และยังไม่ซ้ำใน `public.users.phone`** — หากผ่านทั้งหมดให้บันทึกลง `public.users.phone` อัตโนมัติ (หากรูปแบบผิดหรือซ้ำ ให้เว้น `NULL` อย่างปลอดภัยโดยไม่ทำให้ Trigger ล้มเหลว เพื่อให้ `PostAuthHandler` ส่งต่อไปหน้า `CompletePhonePage`)
     - **Auto-assign กลุ่ม Default (`customer` / `ลูกค้า`)** โดยอ้างอิงกลุ่ม customer ที่ระบุแน่นอนฝั่ง Server ไม่รับ group จาก metadata และไม่ fallback ไปกลุ่มแรก; หากไม่พบกลุ่มให้ fail closed และแจ้งผู้ดูแล
     - ใช้ `ON CONFLICT (id) DO NOTHING` / อัปเดตเฉพาะข้อมูลที่ยังว่าง เพื่อไม่เขียนทับข้อมูลที่ผู้ใช้แก้ไขเองหรือกลุ่มสิทธิ์เดิม
   - [ ] สร้าง **Server-side RPC Functions**:
     - `complete_social_user_phone(p_phone TEXT)`: ใช้ `auth.uid()` ระบุเจ้าของ, ตรวจรูปแบบ `^0[689]\d{8}$` และเบอร์ซ้ำรวม hardcoded admin mapping, จัดการ concurrent `unique_violation`, อัปเดตเบอร์และสถานะ onboarding ใน transaction เดียว; ซิงก์ metadata เท่าที่จำเป็นโดยไม่ใช้เป็นแหล่งสิทธิ์
     - `verify_social_login_allowed`: ใช้ผลตรวจฝั่ง Server สำหรับ UX ได้ แต่ **ห้ามเชื่อ `p_provider` ที่ Client ส่งมาเป็นหลักฐาน Provider ของ Session** และห้ามนับ RPC นี้เป็นกลไกป้องกัน Auto-Link หรือป้องกันการเรียก API โดยตรง
     - RPC แบบ `SECURITY DEFINER` ต้องจำกัด `EXECUTE`, กำหนด `search_path`, ตรวจตัวตน/สิทธิ์และเข้าถึงเฉพาะข้อมูลที่จำเป็น; การใช้ RPC อย่างเดียวไม่ป้องกัน enumeration หากยังคืนอีเมลให้ผู้เรียกก่อนล็อกอิน
2. **Server Security Gate และ Permission/RLS**
   - [ ] ก่อนเปิด Google/Facebook ให้ทำ PoC บน staging เพื่อบังคับนโยบาย verified-email customer เท่านั้น และ **ไม่ให้เกิด Auto-Link สำหรับ staff/owner/admin ที่ไม่เคยผูกเอง** โดยตรวจทั้ง `auth.identities` และการออก/ใช้ Session จริง; `PostAuthHandler` หลัง OAuth และการ unlink ภายหลังไม่ถือว่าป้องกันได้
   - [ ] ประเมินกลไก Auth ที่ Supabase รุ่นใช้งานจริงรองรับร่วมกับ RLS/RPC/Edge Function โดยพิสูจน์จุดเวลาและแหล่งหลักฐาน Provider ของ **แต่ละ Session**, รวม token refresh และหลาย Session พร้อมกัน. Auth Hook ก่อนออก token เป็นทางเลือกหนึ่ง ไม่สมมติว่าแยก Provider หรือ rollback identity ได้จนกว่าจะทดสอบ
   - [ ] เฉพาะ Server ที่ตรวจสอบ identity และการผูกแบบสมัครใจจาก Session ที่เชื่อถือได้แล้วเท่านั้นที่บันทึก `explicitly_linked = true`; ห้ามอนุมานจาก Provider/email หรือ flag ที่ Client ส่งมา
   - [ ] บังคับ `is_active`, สิทธิ์กลุ่ม และสถานะ Phone Gate สำหรับ protected data/actions ที่ Server/RLS/RPC และใน Edge Function ที่ใช้ `service_role`; แยกสิทธิ์ Guest, Phone RPC และ Password Recovery ที่จำเป็น ไม่พึ่งการซ่อนหน้า/`PopScope` หรือ `signOut()` อย่างเดียว
   - [ ] ตรวจ grants และ policy ที่ใช้งานจริงของ `users`, `user_group_members`, `user_groups`, `group_page_permissions`, `group_tab_permissions`, `group_action_permissions` และตารางธุรกิจที่เกี่ยวข้อง; จำกัดการแก้สิทธิ์ให้ผู้มีอำนาจจริง และตรวจทุก policy ที่ยัง permissive
   - [ ] แก้ `PermissionService` ให้ fail closed ทั้ง Page/Tab/Action แบบ async/sync และเมื่อ query ล้มเหลวหรือเปลี่ยนผู้ใช้; ล้าง cache ของผู้ใช้ก่อนหน้าและกำหนดสิทธิ์ Guest/Customer อย่างชัดเจน
   - [ ] หากยังพิสูจน์การป้องกัน Auto-Link และการเข้าถึงโดยตรงไม่ได้ ให้คง Provider Flag เป็น `false` จนแก้และทดสอบผ่าน ไม่ใช้ cleanup หรือ `signOut()` หลังได้รับ Session เป็นข้อยกเว้น
3. **อัปเกรด Auth Flow เป็น PKCE & ตรวจเช็ก Recovery Non-Regression**
   - [ ] เปลี่ยน `AuthFlowType.implicit` เป็น `AuthFlowType.pkce` ใน `lib/services/supabase_service.dart`
   - [ ] ตรวจสอบการทำงานร่วมกับ `AuthStateObserver` (`lib/auth_state_observer.dart`) ว่าลิงก์ Reset Password (`?code=UUID&type=recovery`) และ OTP 6 หลัก ยังนำทางไป `ResetPasswordPage` ได้ปกติ
   - [ ] ทดสอบ recovery link ใน browser/อุปกรณ์เดียวกับที่เริ่ม PKCE ซึ่งเก็บ verifier ไว้ และกรณีเปิดคนละ browser/อุปกรณ์; ทดสอบ OTP 6 หลักเป็นช่องทาง cross-device, expired/reused code และไม่ให้ Social/Phone Gate แย่งนำทางระหว่าง recovery
4. **ตั้งค่า Deep Link (Android) และ Web Redirect**
   - [ ] Android (`android/app/src/main/AndroidManifest.xml`): เพิ่ม `<intent-filter>` สำหรับ `com.treelawzoo.app://login-callback` และ `<queries>` สำหรับ Browser / Chrome Custom Tabs / แอป LINE
   - [ ] Supabase Dashboard: เพิ่ม `com.treelawzoo.app://login-callback` และ Web Callback URLs ลงใน Allowed Redirect URLs
   - *(หมายเหตุ: การตั้งค่า `Info.plist` / `AppDelegate.swift` สำหรับ iOS เลื่อนไปทำใน Phase 7 ตามคำตัดสินใจ)*
5. **ออกแบบ Centralized Auth, Phone Gate & Avatar Helpers**
   - [ ] สร้างโครงสร้าง `SocialAuthService` (`lib/services/social_auth_service.dart`) เป็น Facade กลางสำหรับ Google / LINE / Facebook และเก็บ Pending Return Route (`returnToMenu`, `returnToBooking`, `returnToRoomBooking`) ลง `SharedPreferences` ก่อนยิง OAuth
   - [ ] สร้าง `PostAuthHandler` ที่ทำงานหลังล็อกอินและ Startup / `AuthStateObserver` โดยใช้ผล Server Security Gate เพื่อ UX และจัดลำดับ Password Recovery ก่อนการนำทางอื่น:
     1. หาก Server ปฏิเสธเพราะ `is_active == false` หรือ `STAFF_MANUAL_LINK_REQUIRED` ให้แจ้งข้อความภาษาไทยและจัดการ Session; การบังคับสิทธิ์ต้องทำฝั่ง Server ตามข้อ 2 ด้วย
     2. หาก Phone Gate ตามข้อ 1.2 มีผลและ `public.users.phone` **ว่าง/NULL** ให้นำทางไป `CompletePhonePage` พร้อม Pending Return Route — **ข้าม `CompletePhonePage` อัตโนมัติใน 3 กรณี:**
        - Auto-extract & normalize เบอร์โทรจาก Provider/Auth metadata สำเร็จ (ถูกต้องและไม่ซ้ำ)
        - Auto-Link เข้าบัญชีลูกค้าเดิมที่มี `public.users.phone` อยู่แล้ว
        - Returning Social User ที่เคยผ่าน `CompletePhonePage` แล้ว
     3. เรียก `PermissionService.loadPermissions(forceRefresh: true)`
     4. ดึง Pending Return Route แล้วนำทางไปยังหน้าเป้าหมาย (`isGuestMode: false`)
   - [ ] รวมจุดจัดการ callback ของ Supabase OAuth, LINE Web และ Recovery ไม่ให้แย่งหรือแลก code ซ้ำ; เก็บ Pending Return Route เป็นค่า allowlist ที่มีอายุและล้างเมื่อสำเร็จ/ยกเลิก ไม่เก็บ token ใน route storage
   - [ ] แก้ `MyHomePage` (`lib/main.dart`) ให้ดึง `Supabase.instance.client.auth.currentUser` แบบ reactive แทนการ cache เป็น `final` ครั้งเดียวเมื่อสร้าง State
   - [ ] แก้ `_getOptimizedAvatarUrl()` ใน `lib/pages/user_profile_page.dart` ให้เติม transformation parameters เฉพาะ Supabase Storage URL; ตรวจ regression ของ `home_avatar.dart` โดยไม่สมมติว่ามี bug เดียวกัน
6. **Legacy Login, Privacy และ Logs**
   - [ ] จัดการ lookup ด้วยเบอร์/username เมื่อ `users.email = NULL` โดยไม่ส่ง `NULL` ให้ `signInWithEmail`, ไม่เผลอใช้ hardcoded fallback กับบัญชีผิด และแสดง error ที่เหมาะสม
   - [ ] ตรวจ anon access และความเสี่ยง enumeration ของ lookup เดิม; ออกแบบทางเลือกที่ยังคง Login เดิม เช่น Server-side credential exchange พร้อม TLS, rate limit และข้อความทั่วไป หากจำเป็น โดยไม่ส่งอีเมลกลับ Client และไม่ log รหัสผ่าน
   - [ ] นำ access token log ใน `SupabaseService.signUpWithEmail()` ออก และตรวจไม่ log refresh/ID token, OTP, authorization code, token hash หรือ Secrets ใน Auth/Edge Function

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `lib/database/social_auth_foundation_migration.sql` (ไฟล์ใหม่)
- `lib/services/supabase_service.dart`
- `lib/auth_state_observer.dart`
- `lib/services/permission_service.dart`, `lib/services/user_group_service.dart`
- `lib/database/s13_rls_audit.sql`, `lib/database/permissions_migration.sql` และ RLS/RPC ที่ตรวจพบจริง
- `lib/services/social_auth_service.dart` (ไฟล์ใหม่)
- `lib/main.dart`, `lib/pages/user_profile_page.dart`, `lib/widgets/home_avatar.dart`
- `android/app/src/main/AndroidManifest.xml`

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] User จำลองที่ไม่มี email (`is_synthetic_email = true`) สร้างใน `public.users` (`email = NULL`) + สุ่ม `username` ไม่ซ้ำ + ได้กลุ่ม `customer` อัตโนมัติ
- [ ] RPC `complete_social_user_phone` บันทึกเบอร์ 10 หลักได้และปฏิเสธเบอร์ซ้ำ/ผิดรูปแบบจากฝั่ง server
- [ ] ทดสอบด้วย Client ที่ไม่เรียก `PostAuthHandler`: staff ที่ไม่เคยผูกไม่เกิด identity auto-link และเข้า protected API ไม่ได้; ผู้ถูกระงับเข้า protected API ไม่ได้แม้มี Session; ลูกค้าไม่สามารถปลอม `explicitly_linked` หรือแก้ permission
- [ ] บัญชี Social ที่ Phone Gate ค้างเข้า protected API ไม่ได้และล้างเบอร์ผ่าน Profile/API ไม่ได้; บัญชีเดิมที่ยังไม่เริ่ม Social onboarding และ Guest ยังคงใช้งานตามขอบเขตเดิม
- [ ] ทดสอบ auto-normalize เบอร์จาก metadata (`+6681-234-5678` → `0812345678`): ถ้าถูกต้องและไม่ซ้ำ → บันทึกและข้าม `CompletePhonePage`; ถ้าผิดรูปแบบหรือซ้ำ → เว้น `NULL` ไม่ crash และส่งเข้า `CompletePhonePage`
- [ ] Android deep link เปิดกลับแอปได้; Recovery OTP และ link ผ่าน regression ตามข้อจำกัด PKCE รวม same-device/cross-device โดยไม่มี callback/navigate ซ้ำ
- [ ] รูปโปรไฟล์ external URL แสดงผลได้โดยไม่ถูกต่อ query string ของ Supabase
- [ ] ไม่พบ access/refresh/ID token, OTP หรือ Auth code ใน log ที่ทดสอบ และ iOS/Android/Web Login เดิมไม่ regression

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
   - [ ] เชื่อม `AuthChangeEvent.signedIn` จาก OAuth Redirect เข้าจุดจัดการ Auth กลาง; หาก `LoginPage` มี listener ต้องยกเลิก subscription เมื่อ dispose และไม่ให้ทำงานซ้ำกับ `AuthStateObserver` หรือแย่ง Password Recovery
   - [ ] เพิ่มตัวแปลง Error ภาษาไทยที่เป็นมิตร (เช่น กดยกเลิก, เน็ตหลุด, บัญชีถูกระงับ, บัญชีพนักงานต้องผูกเองในโปรไฟล์)
4. **สร้างหน้าบังคับกรอกเบอร์โทรศัพท์ (`lib/pages/complete_phone_page.dart`)**
   - [ ] ออกแบบ UI สอดคล้องกับธีม Gradient ของ `LoginPage` / `RegisterPage`:
     - ช่องกรอกเบอร์โทรศัพท์ 10 หลัก (เฉพาะตัวเลข, ตรวจรูปแบบไทย `^0[689]\d{8}$` แบบเดียวกับ `RegisterPage`)
     - แสดงข้อความอธิบายชัดเจนว่าใช้สำหรับติดตามคิว / ติดต่อยืนยันการจองโต๊ะและที่พัก
     - ปุ่ม **"ยืนยันเบอร์โทรศัพท์และเข้าใช้งาน"** → เรียก RPC `complete_social_user_phone(p_phone)` → แสดง error ภาษาไทยทันทีถ้าเบอร์ซ้ำ
     - ล็อคการกดย้อนกลับด้วย `PopScope(canPop: false)` เพื่อ UX โดยให้ Server บังคับ Phone Gate ด้วย ไม่ถือว่า UI ป้องกันการเรียก API โดยตรง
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
- [ ] บัญชีทุกบทบาทที่เริ่ม Social onboarding แล้วยังไม่ผ่าน Phone Gate ข้ามด้วยรหัสผ่านหรือการเรียก API ตรงไม่ได้; บัญชีเก่าที่ไม่เคยเริ่ม Social onboarding ยังล็อกอินแบบเดิมได้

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
   - [ ] เลือกและระบุเวอร์ชัน `google_sign_in` ที่ทดสอบกับ Flutter/Dart และ Supabase ที่ล็อกอยู่; ตรวจ API ของเวอร์ชันนั้นก่อนเพิ่มใน `pubspec.yaml`
   - [ ] ทำ PoC nonce แบบสุ่มใหม่ **ทุกครั้งที่ยืนยันตัวตน**: `google_sign_in` v7 รองรับ `nonce` ใน `initialize()` แต่ singleton ต้อง initialize ครั้งเดียว จึงห้ามสมมติว่าส่ง nonce ใหม่ใน `authenticate()` ได้หรือใช้ nonce เดิมซ้ำเพื่ออ้างว่าป้องกัน replay
   - [ ] ทดสอบการใช้ ID token/nonce ซ้ำกับ Supabase รุ่นจริงและบันทึกขอบเขตการป้องกัน; nonce ที่ตรงกันไม่ได้พิสูจน์ด้วยตัวเองว่า Server บังคับใช้ครั้งเดียว หากพบช่องว่างให้กำหนดและทดสอบมาตรการป้องกันก่อนเปิดใช้งาน
   - [ ] หากเวอร์ชันที่เลือกยังส่ง nonce ใหม่ต่อครั้งไม่ได้ ให้พิสูจน์ Native Android adapter/SDK ที่รองรับตามเอกสารก่อนเปิด Flag โดยยังคง Android Native ID Token ตามแผน; ห้ามเปิด Skip nonce check หรือถอด nonce เพื่อให้ผ่านโดยไม่บันทึกและทบทวนผลกระทบด้านความปลอดภัย
   - [ ] ตรวจสอบ `android/app/build.gradle.kts` (`minSdk = 30`) และ ProGuard/R8 rules สำหรับ release build
3. **เชื่อมต่อ Flow การล็อกอิน, Phone Gate & ออกจากระบบ**
   - [ ] **Android:** ใช้ Native Google Sign-In/adapter ที่ PoC ผ่าน ส่ง SHA-256 hash ของ nonce ใหม่ต่อครั้งให้ Google และส่ง raw nonce ให้ Supabase ผ่าน `signInWithIdToken`; ตรวจ token และ access token ตาม API/เวอร์ชันที่ใช้จริง
   - [ ] **Web:** บันทึก Pending Return Route → เรียก `Supabase.instance.client.auth.signInWithOAuth(OAuthProvider.google, redirectTo: ...)`
   - [ ] ส่งผลลัพธ์เข้า `PostAuthHandler`:
     - หากตรงกับอีเมลพนักงาน/แอดมินที่ยังไม่เคยผูกเอง → Server ต้องปฏิเสธ Auto-Link/การเข้าถึงตาม Phase 1 แล้ว Client แสดงข้อความ; การ `signOut()` อย่างเดียวไม่พอ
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
- [ ] ทดสอบ nonce ใหม่ในการล็อกอินซ้ำ/สลับบัญชี, token หรือ nonce ผิด และการเรียก API ตรงของ staff ที่ยังไม่ผูก; ไม่เปิด Flag หากยังพิสูจน์ Security Gate ไม่ผ่าน

> ระหว่าง Phase 3–5 หน้าผูกบัญชีด้วยตนเองอาจยังไม่พร้อมจนถึง Phase 6: บัญชี staff ที่ยังไม่ผูกให้ใช้ Login เดิมและแสดงข้อความตรงกับความสามารถที่เปิดจริง ไม่แจ้งให้กดเมนูที่ยังไม่มี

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
   - [ ] สร้าง nonce/attempt แบบสุ่มฝั่ง Server ผูกกับคำขอ, จำกัดอายุและใช้ได้ครั้งเดียว; Verify LINE ID Token ผ่าน `https://api.line.me/oauth2/v2.1/verify` โดยตรวจ `aud == LINE_CHANNEL_ID`, `exp`, `iss`, `sub` และ nonce ที่ Server คาดหวัง ไม่เชื่อ nonce ที่ Client ส่งมาอย่างเดียว
   - [ ] แยกการรับคำขอ Login ที่ยังไม่มี Supabase Session ออกจากโหมด Link: กำหนดการตรวจ JWT ของ Edge Function ให้ตรง flow, ตรวจ LINE token เองและจำกัดอัตราคำขอ; โหมด Link ต้องตรวจ Supabase user JWT และสิทธิ์ผูกบัญชีฝั่ง Server ทุกครั้ง แม้ endpoint รองรับ anonymous login
   - [ ] ค้นหาหรือสร้างผู้ใช้ใน Supabase Auth (`auth.admin`):
     1. ค้นหาใน `public.user_social_identities` ด้วย `(provider = 'line', provider_user_id = lineSub)` ก่อนเสมอ
     2. หากยังไม่เคยผูก และพิสูจน์ตามข้อมูลที่เชื่อถือได้ของ LINE ว่า `email` ยืนยันแล้ว → ตรวจสอบกลุ่มสิทธิ์ของบัญชีที่มีอีเมลตรงกัน; หากยืนยันไม่ได้ห้าม Auto-Link:
        - **ถ้าเป็นกลุ่ม `staff` / `owner` / `admin`:** ปฏิเสธทันที (`403 STAFF_MANUAL_LINK_REQUIRED`) ห้าม Auto-Link
        - **ถ้าเป็นกลุ่ม `customer`:** อนุญาตให้ Auto-Link และบันทึกแถวใน `public.user_social_identities`
     3. หากเป็นผู้ใช้ใหม่:
        - **กรณีไม่มี Email:** สร้าง user ด้วย **Synthetic Email** (`line_<sha256_prefix>@social.treelawzoo.local`) ผ่าน provisioning ที่เชื่อถือได้; เก็บ `public.users.email = NULL` และสถานะ synthetic ฝั่ง Server โดยไม่เชื่อ flag ที่ Client แก้ได้
        - **กรณีมี Email:** สร้าง user ด้วยอีเมลจริงจาก LINE และตั้ง `is_synthetic_email = false`
        - บันทึก `public.user_social_identities`
   - [ ] ตรวจสอบ `public.users.is_active` ใน Edge Function ก่อนออก Session (ถ้าถูกระงับคืน `403 USER_DISABLED`)
   - [ ] **Session Bridge PoC:** ระบุ API ที่ Supabase รุ่นใช้งานจริงรองรับเพื่อแลก LINE identity ที่ตรวจแล้วเป็น Session; `auth.admin` ไม่ได้มีขั้นตอน mint access/refresh token ตามที่แผนเดิมสมมติไว้
     - อาจประเมิน `auth.admin.generateLink` + `verifyOTP(tokenHash: ..., type: OtpType.email)` เป็น **ทางเลือก PoC เท่านั้น** ไม่ใช่วิธีเดียวหรือข้อสรุปด้านความปลอดภัย: ผูกกับ `auth.users.id` ที่ยืนยันแล้ว ห้ามรับ email/UID เป้าหมายจาก Client และทดสอบผลต่อ email identity, การสร้างบัญชี, auth method, recovery และ Server Security Gate
     - token hash เป็น bearer credential แม้ชื่อมีคำว่า hash; ส่งผ่าน TLS เท่านั้น ห้าม log/เก็บใน URL หรือ storage ถาวร, ตรวจการใช้ซ้ำและอายุ, ห้ามส่ง service-role key ไป Client. หากใช้ refresh token กับ `setSession` ต้องทดสอบการ refresh และ session provenance จริง
     - หากยังไม่พิสูจน์ว่า Session ผูกกับ LINE identity และบังคับ `is_active`/สิทธิ์/Phone Gate ได้อย่างปลอดภัย ให้คง `ENABLE_LINE_LOGIN=false`
3. **เชื่อมต่อ Flutter Client (`flutter_line_sdk` บน Android + Web PKCE)**
   - [ ] เลือกเวอร์ชัน `flutter_line_sdk` ที่เข้ากับ Flutter/Dart, Android และ iOS ของโปรเจกต์; v3 ต้องการ Flutter 3.44 / Dart 3.12 / iOS 15 ขณะที่ iOS target เดิมเป็น 13. ทดสอบ iOS build เดิมแม้ซ่อนปุ่ม และไม่ยกระดับ deployment target โดยไม่ประเมินผลกระทบ
   - [ ] เรียก `LineSDK.instance.setup(channelId)` หนึ่งครั้งก่อนเรียก SDK เฉพาะแพลตฟอร์มที่รองรับ
   - [ ] ตั้งค่า **Android (`AndroidManifest.xml`):** ตรวจ `<queries>` และ scheme ที่ `flutter_line_sdk` ต้องการสำหรับสลับเข้าแอป LINE
   - [ ] **Web:** สร้าง Authorization URL (`https://access.line.me/oauth2/v2.1/authorize`) พร้อม `state` + nonce + `code_challenge` (PKCE S256); เก็บ state/verifier ชั่วคราวให้รอด full-page reload, ผูกกับ attempt/แท็บ, ตรวจ state และ redirect URI แบบ allowlist แล้วล้างเมื่อใช้/หมดอายุ
   - [ ] จัดจุดรับ LINE callback ตอน startup ให้แยกจาก Supabase OAuth/Recovery ก่อน exchange และไม่แลก code สองครั้ง; ส่งผล Session จาก bridge ที่ PoC ผ่านให้ `PostAuthHandler` และ Phone Gate
   - [ ] อัปเดต `_logout()` ให้เรียก `LineSDK.instance.logout()` เมื่อใช้ LINE
   - [ ] เปิด `ENABLE_LINE_LOGIN=true` (บน Android และ Web)

#### Sequence Diagram การยืนยันตัวตนผ่าน LINE

```mermaid
sequenceDiagram
    participant App as Flutter App (Android / Web)
    participant LINE as LINE App / OAuth 2.1
    participant EF as Edge Function (line-auth)
    participant DB as Supabase Auth & DB

    App->>EF: Create short-lived, single-use login attempt / nonce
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
    EF->>DB: Check active/role; exchange through proven Session Bridge
    EF-->>App: Session result via the verified bridge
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
- [ ] Replay token/nonce/code, state ไม่ตรง, callback ซ้ำ และการเปลี่ยน `redirectUri` ถูกปฏิเสธ; Session Bridge และ direct API ผ่าน security tests ตาม Phase 1
- [ ] เลือก SDK ที่ build ได้ทั้ง Android และ iOS target ที่รองรับ โดย iOS ยังไม่แสดง Social Login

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
   - [ ] ตรวจ `external_facebook_email_optional`/ความสามารถของ Supabase Auth ที่ใช้จริง และทดสอบบัญชี Facebook ที่ไม่ส่ง email บน staging; บันทึกค่า `auth.users.email`, `public.users.email`, identities และผล recovery โดยไม่บันทึกข้อมูลส่วนบุคคล
   - [ ] **Release Gate:** Built-in Facebook ไม่ได้รับประกันว่าจะสร้าง synthetic email เองเมื่อไม่มี email และ Trigger ของ `public.users` ไม่ได้แก้ `auth.users.email`; ต้องพิสูจน์วิธีที่รองรับและปลอดภัยให้ตรงการตัดสินใจข้อ 2 ก่อนเปิด Flag. หากทำไม่ได้ ให้คง Flag ปิดและนำข้อจำกัดมาทบทวนแนวทาง ไม่เปลี่ยนการตัดสินใจเงียบ ๆ
2. **สร้าง Meta Data Deletion Callback (`supabase/functions/facebook-data-deletion/index.ts`)**
   - [ ] Meta บังคับให้แอปที่เปิด Live Mode ต้องมี **Data Deletion Request URL**
   - [ ] พัฒนา Edge Function รับ `signed_request` จาก Meta → ตรวจสอบ HMAC-SHA256 ด้วย `FACEBOOK_APP_SECRET` (เก็บใน Supabase Secrets) → ดำเนินการตามขอบเขตลบ/Anonymize ที่กำหนด → คืน JSON `{ url, confirmation_code }` และหน้าสถานะตามสเปกของ Meta
   - [ ] รองรับคำขอจาก Meta ที่ไม่มี Supabase user JWT ด้วยการตั้งค่า endpoint และตรวจลายเซ็นเอง, ปฏิเสธ signature ผิด และรองรับ retry แบบ idempotent; ตรวจข้อมูล Facebook ที่เก็บจริงรวม `auth.identities` ไม่สมมติว่าลบแถวใน `user_social_identities` แล้ว unlink หรือได้ลบข้อมูลครบ
3. **เชื่อมต่อ Flutter Client (`signInWithOAuth`)**
   - [ ] ใช้ `Supabase.instance.client.auth.signInWithOAuth(OAuthProvider.facebook, redirectTo: ..., scopes: 'public_profile email')` ผ่าน Chrome Custom Tabs (Android) และ Redirect (Web)
     - *ข้อดีตามแนวทางที่เลือก:* ไม่ต้องลง `flutter_facebook_auth`, ไม่ต้องใส่ Facebook Client Token/Secret ในแอป, และลดภาระดูแล SDK
   - [ ] รองรับกรณีบัญชี Facebook สมัครด้วยเบอร์โทรศัพท์ (ไม่มี `email` จาก Meta):
     - ทดสอบทั้ง provider ที่ส่ง email และไม่ส่ง email; หลังผ่าน PoC ให้ใช้กลไก Auth/provisioning ที่พิสูจน์แล้วสำหรับ synthetic ใน `auth.users` และให้ Trigger จัดการ `NULL` ใน `public.users` ตามข้อ 2 พร้อม Phone Gate โดยไม่สมมติผลของ Built-in OAuth ล่วงหน้า
   - [ ] ทดสอบด้วย Meta Test Users ใน Development Mode ก่อนยื่น **App Review** และสลับเป็น **Live Mode**
   - [ ] เปิด `ENABLE_FACEBOOK_LOGIN=true` (บน Android และ Web)

#### ไฟล์ / ระบบที่เกี่ยวข้อง
- `supabase/functions/facebook-data-deletion/index.ts` (ไฟล์ใหม่)
- `lib/services/social_auth_service.dart`
- `android/app/src/main/AndroidManifest.xml` (ใช้ Deep Link จาก Phase 1)

#### เกณฑ์ผ่าน (Acceptance Criteria)
- [ ] ล็อกอินด้วย Facebook สำเร็จทั้ง Android และ Web (ทั้งกรณีมีและไม่มี Email) และบังคับผ่าน `CompletePhonePage` สำหรับผู้ใช้ใหม่
- [ ] บัญชี `staff`/`admin` ที่ไม่เคยผูกเองไม่เกิด Auto-Link และไม่สามารถเข้า protected API ได้ แม้ไม่เรียก `PostAuthHandler`
- [ ] Meta Data Deletion Callback Endpoint ทดสอบจำลอง `signed_request` ผ่านและคืน `confirmation_code` ถูกต้อง
- [ ] Facebook ไม่มี email ผ่าน PoC ตาม synthetic-email decision หรือยังคง Flag ปิด; signature ผิดและ callback ซ้ำจัดการได้ถูกต้อง
- [ ] กด Cancel บนหน้า Facebook Consent → กลับหน้า `LoginPage` อย่างปลอดภัยโดยไม่ค้าง Loading

---

### Phase 6: Account Linking, Profile UX, Security Hardening & Release Readiness

#### เป้าหมาย (Objective)
เพิ่มระบบผูก/ถอดบัญชี Social ในหน้าโปรไฟล์ (สำหรับทั้งลูกค้าและพนักงาน/แอดมิน), ปรับ UX ให้เหมาะกับ Social User ที่ไม่มีอีเมลหรือรหัสผ่าน, และตรวจสอบความปลอดภัยครบตามมาตรฐาน MASVS-L1 ก่อนปล่อย Android & Web Production

#### ขอบเขตงาน (Tasks Checklist)
1. **ส่วน "บัญชีที่เชื่อมต่อ (Connected Accounts)" ใน `lib/pages/user_profile_page.dart`**
   - [ ] แสดงสถานะการเชื่อมต่อของ Google, LINE, Facebook (และ Email/Password)
   - [ ] ปุ่ม **เชื่อมต่อเพิ่ม (Link):**
     - Google / Facebook: ประเมินและเปิด Manual Identity Linking ตาม Supabase ที่ใช้จริง; ใช้ `auth.linkIdentity(...)` และให้ Server ยืนยันผลการผูกก่อนบันทึก `explicitly_linked = true`
     - LINE: เรียก Edge Function `line-auth` ในโหมด `link` พร้อม `Authorization: Bearer <supabase_jwt>` ที่ตรวจสอบแล้วฝั่ง Server
     - ผูกหลักฐานกับ user, provider, provider subject และ link intent ที่เริ่มจาก Session เดิมซึ่งเชื่อถือได้; ห้ามให้ Client ตั้ง `explicitly_linked` หรืออ้าง provider เอง และต้องทดสอบว่าการบล็อก Auto-Link ใน Phase 1 ไม่ขัดขวาง manual link ที่ถูกต้อง
     - **หมายเหตุสำคัญสำหรับ Staff / Owner / Admin:** นี่คือช่องทางเดียวที่บัญชีพนักงานและแอดมินสามารถผูก Google / LINE / Facebook เข้ากับบัญชีของตนเองได้
   - [ ] ปุ่ม **ยกเลิกการเชื่อมต่อ (Unlink):** ป้องกันไม่ให้ปลดช่องทางล็อกอินสุดท้ายออก (ต้องเหลืออย่างน้อย 1 Identity หรือมี Email+Password)
2. **Profile UX สำหรับ Social Users (ไม่มีรหัสผ่าน / Synthetic Email)**
   - [ ] ปรับ `lib/pages/user_profile_page.dart`:
     - กรณี `is_synthetic_email == true` หรือ `email == null`: **ซ่อนอีเมลจำลอง** จากหน้าจอ แสดงเป็น "ยังไม่ได้ระบุอีเมล" และมีปุ่มให้เพิ่ม/ยืนยันอีเมลจริงได้ภายหลัง
     - ตรวจสอบกรณี Social user ยังไม่เคยตั้งรหัสผ่าน: เปลี่ยนปุ่ม "เปลี่ยนรหัสผ่าน" เป็น "ตั้งรหัสผ่านเข้าใช้งาน"
     - ป้องกันการล้างเบอร์เมื่อบัญชีอยู่ภายใต้ Phone Gate ผ่านทั้ง Profile และ API; เมื่อเพิ่มอีเมลจริงให้ยืนยันและซิงก์ `auth.users` / `public.users` อย่างปลอดภัย พร้อมทดสอบ Login ด้วยรหัสผ่าน/เบอร์/username
   - [ ] ปรับ `lib/widgets/change_password_dialog.dart`:
     - ถ้าผู้ใช้ไม่เคยตั้งรหัสผ่าน (login ผ่าน Social อย่างเดียว) ให้ซ่อนช่อง "รหัสผ่านปัจจุบัน" และใช้ `auth.updateUser(UserAttributes(password: ...))`
   - [ ] ปรับ `lib/widgets/forgot_password_dialog.dart`:
     - ป้องกันไม่ให้ผู้ใช้กรอกหรือส่ง OTP ไปยัง Synthetic Email (`@social.treelawzoo.local`)
3. **ความเข้ากันได้กับระบบ POS / Staff (`SessionGuard`)**
   - [ ] ตรวจสอบการทำงานของ `SessionGuard` (`lib/widgets/session_guard.dart`) สำหรับพนักงาน/ผู้จัดการที่ผูก Social Login แล้ว (การล็อคหน้าจอ 15 นาทีและปลดด้วย Manager PIN ยังคงทำงานได้ตามปกติเพราะอ้างอิง `currentUser.id`)
4. **Security Hardening & Quality Gates (Android & Web Release)**
   - [ ] ขยาย `lib/database/s13_rls_audit.sql` หรือสร้าง audit เพิ่มให้ครอบคลุมตาราง Auth/permission และตรวจ **เนื้อหา policy/grants** ไม่ใช่เพียงมี RLS; เปรียบเทียบกับ baseline บน Supabase จริง
   - [ ] ทดสอบสิทธิ์ด้วย anon, customer, staff, disabled user และ Session ที่ Phone Gate ค้าง ทั้งผ่าน Client และเรียก API/RPC โดยตรง รวมการแก้ identity/permission ที่ห้ามทำ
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

`config.env` เป็น Flutter asset ตาม `pubspec.yaml` จึงถือว่า Client/Web อ่านได้แม้ไฟล์ไม่อยู่ใน Git. ห้ามใส่ Secrets ใน asset หรือ `--dart-define`; ห้าม log access/refresh/ID token, OTP, authorization code, token hash, signed request หรือข้อมูลอ่อนไหว และให้แก้ access-token log ที่พบใน `SupabaseService.signUpWithEmail()` ใน Phase 1

---

## 6. ตารางทดสอบรวมก่อนขึ้น Production (Master Test Matrix)

### 6.1 ขอบเขต Active Release (Android & Web — Phase 3–6)

| กรณีทดสอบ (Scenario) | Google (Android / Web) | LINE (Android / Web) | Facebook (Android / Web) | ผลลัพธ์ที่คาดหวัง |
|---|:---:|:---:|:---:|---|
| 1. ผู้ใช้ใหม่ → **Mandatory Phone Gate** | [ ] | [ ] | [ ] | สร้าง `public.users` + กลุ่ม `customer`; หากยังไม่มีเบอร์ให้เข้า `CompletePhonePage`, หาก auto-extract เบอร์ที่ถูกต้องและไม่ซ้ำได้ให้ข้าม |
| 2. ปิดแอป/รีเฟรช Web ค้างที่ `CompletePhonePage` | [ ] | [ ] | [ ] | เปิดใหม่ยังติดอยู่ที่ `CompletePhonePage` ห้ามข้ามเข้าแอปจนกว่าจะกรอกเบอร์หรือออกจากระบบ |
| 3. กรอกเบอร์ซ้ำ / ผิดรูปแบบ / กดยกเลิกใน `CompletePhonePage` | [ ] | [ ] | [ ] | เบอร์ซ้ำ/ผิดแจ้งเตือนภาษาไทย, กด "ยกเลิกและออกจากระบบ" → `signOut()` กลับ Guest Mode |
| 4. ผู้ใช้เดิมที่มี `phone` แล้วกลับมาล็อกอินซ้ำ | [ ] | [ ] | [ ] | ข้าม `CompletePhonePage` และเข้าแอปด้วยสิทธิ์เดิมทันที |
| 4b. Auto-extract & Normalize เบอร์จาก metadata | [ ] | [ ] | [ ] | เบอร์จาก metadata ที่ถูกต้องและไม่ซ้ำ (`+668...` → `08...`) บันทึกและข้าม `CompletePhonePage`; เบอร์ผิดรูปแบบ/ซ้ำ ไม่ crash และส่งเข้า `CompletePhonePage` |
| 5. บัญชี Social **ไม่มี Email** (Synthetic Email) | N/A | [ ] | [ ] | สมัคร/ล็อกอินสำเร็จ, `public.users.email = NULL`, ซ่อนอีเมลจำลองในโปรไฟล์ & กัน `ForgotPasswordDialog` |
| 6. อีเมลตรงกับบัญชี `staff`/`owner`/`admin` ที่ไม่เคยผูก | [ ] | [ ] | [ ] | Server บล็อก Auto-Link และ protected API แม้ไม่เรียก Client handler; แจ้งช่องทางเดิมและ manual link เมื่อ UI พร้อม |
| 7. บัญชีถูกปิดการใช้งาน (`is_active = false`) | [ ] | [ ] | [ ] | Server ปฏิเสธ protected API แม้มี Session เดิม; Client แจ้งระงับและจัดการ sign out |
| 8. เข้าจาก Guest Flow (`returnToMenu` / `Booking` / `RoomBooking`) | [ ] | [ ] | [ ] | หลังล็อกอิน (และผ่าน `CompletePhonePage` ถ้าเป็นผู้ใช้ใหม่) กลับไปหน้าที่ค้างไว้ใน User Mode |
| 9. บน iOS เมื่อ `ENABLE_IOS_SOCIAL_LOGIN=false` | [ ] | [ ] | [ ] | ซ่อนปุ่ม Social ทั้ง 3 ปุ่มและ Divider แสดงเฉพาะฟอร์มล็อกอินเดิม |
| 10. Regression: Email / Phone / Username Login & Password Recovery | [ ] | [ ] | [ ] | ใช้งานได้เหมือนเดิมทุกกรณีหลังเปลี่ยนเป็น `AuthFlowType.pkce` |
| 11. Link / Unlink Social ใน `UserProfilePage` (รวมถึง Staff) | [ ] | [ ] | [ ] | ผูกเพิ่ม/ถอดออกได้, ห้ามถอดช่องทางสุดท้าย, Staff ที่ผูกแล้วล็อกอินด้วย Social นั้นได้ |
| 12. Staff / ลูกค้าที่ Social onboarding ยังขาดเบอร์ | [ ] | [ ] | [ ] | ข้ามด้วย Password, restart, Profile update หรือ API ตรงไม่ได้; Password-only เดิมที่ไม่เคยเริ่ม Social onboarding ไม่ regression |
| 13. ปลอม `explicitly_linked` / provider หรือแก้ permission | [ ] | [ ] | [ ] | Client ปลอมหลักฐาน/แก้สิทธิ์ไม่ได้ และ Server ตรวจจากข้อมูลที่เชื่อถือได้ |
| 14. Replay / callback ซ้ำ / nonce หรือ state ผิด | [ ] | [ ] | [ ] | ปฏิเสธ nonce/state ที่ไม่ตรงและ authorization code ที่ใช้ซ้ำ; LINE ต้องปฏิเสธ attempt ที่ใช้ซ้ำ, Google ต้องทดสอบขอบเขต ID-token replay; ไม่ navigate ซ้ำหรือรั่ว token ใน log |
| 15. Recovery Link และ OTP หลังเปลี่ยนเป็น PKCE | [ ] | [ ] | [ ] | Link ทำงานใน browser/อุปกรณ์ที่มี verifier; ทดสอบกรณีข้ามอุปกรณ์และใช้ OTP ตาม flow ที่รองรับ |
| 16. เบอร์/username ของบัญชีที่ `public.users.email = NULL` | N/A | [ ] | [ ] | ไม่เกิด type error หรือใช้ fallback ผิดบัญชี; ไม่เปิดเผยอีเมลผ่าน lookup และหลังยืนยันอีเมลจริงทดสอบ Login เดิม |
| 17. iOS build เดิมหลังเพิ่ม SDK | [ ] | [ ] | [ ] | Build ได้ตาม target ที่รองรับและปุ่ม Social ยังซ่อน; ไม่ยกระดับ iOS target โดยไม่ได้ประเมินผลกระทบ |

### 6.2 ขอบเขต Deferred Release (Phase 7 — iOS + Sign in with Apple)
- [ ] เปิด `ENABLE_IOS_SOCIAL_LOGIN=true` บน iOS → แสดง Sign in with Apple ควบคู่ Google, LINE, Facebook
- [ ] ทดสอบ Google (`GIDClientID`), LINE (`lineauth2` + `UIScene`), Facebook (`ASWebAuthenticationSession`) และ Sign in with Apple ผ่านบนเครื่อง iOS จริงครบทุกกรณีในตาราง 6.1

---

## 7. เอกสารอ้างอิงสำหรับตรวจสอบก่อน Implement

- [Supabase Identity Linking](https://supabase.com/docs/guides/auth/auth-identity-linking) และ [Custom Access Token Hook](https://supabase.com/docs/guides/auth/auth-hooks/custom-access-token-hook)
- [Supabase Custom OAuth/OIDC Providers](https://supabase.com/docs/guides/auth/custom-oauth-providers) และ [Auth Service Config (`external_facebook_email_optional`)](https://supabase.com/docs/reference/api/v1-update-auth-service-config)
- [Supabase PKCE Flow](https://supabase.com/docs/guides/auth/sessions/pkce-flow), [generateLink](https://supabase.com/docs/reference/javascript/auth-admin-generatelink) และ [Flutter verifyOTP](https://supabase.com/docs/reference/dart/auth-verifyotp)
- [google_sign_in initialize](https://pub.dev/documentation/google_sign_in/latest/google_sign_in/GoogleSignIn/initialize.html) และ [ข้อจำกัด nonce ต่อการล็อกอิน](https://github.com/flutter/flutter/issues/175029)
- [LINE Secure Login](https://developers.line.biz/en/docs/line-login/secure-login-process/), [LINE PKCE](https://developers.line.biz/en/docs/line-login/integrate-pkce/) และ [flutter_line_sdk changelog](https://pub.dev/packages/flutter_line_sdk/changelog)
