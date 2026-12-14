import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class SupabaseService {
  static late String _supabaseUrl;
  static late String _supabaseAnonKey;
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;

    // 1. อ่านจาก --dart-define ก่อน (compile-time, ปลอดภัยสำหรับ production build)
    _supabaseUrl = const String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: '',
    );
    _supabaseAnonKey = const String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: '',
    );

    // 2. ถ้าว่าง ให้อ่านจาก .env (runtime, สำหรับ local dev)
    if (_supabaseUrl.isEmpty || _supabaseAnonKey.isEmpty) {
      try {
        await dotenv.load(fileName: 'config.env');
        if (_supabaseUrl.isEmpty) {
          _supabaseUrl = dotenv.env['SUPABASE_URL'] ?? '';
        }
        if (_supabaseAnonKey.isEmpty) {
          _supabaseAnonKey = dotenv.env['SUPABASE_ANON_KEY'] ?? '';
        }
      } catch (e) {
        debugPrint('Warning: Could not load .env file: $e');
      }
    }

    // 3. ถ้ายังว่าง ให้ fail fast — ห้ามฝังคีย์ใน source (S-7)
    if (_supabaseUrl.isEmpty || _supabaseAnonKey.isEmpty) {
      throw StateError(
        'Supabase credentials not found. '
        'Provide SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define, '
        'or copy .env.example to config.env and fill in the values.',
      );
    }

    await Supabase.initialize(
      url: _supabaseUrl,
      anonKey: _supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );

    _initialized = true;
  }

  static SupabaseClient get client => Supabase.instance.client;

  // Authentication methods
  static Future<AuthResponse> signInWithEmail(
    String email,
    String password,
  ) async {
    try {
      final response = await client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      // Check if user is blocked (is_active = false)
      if (response.user != null) {
        final userData = await client
            .from('users')
            .select('is_active')
            .eq('id', response.user!.id)
            .maybeSingle();

        if (userData != null && userData['is_active'] == false) {
          await client.auth.signOut();
          throw Exception(
            'User account has been disabled. Please contact administrator.',
          );
        }
      }

      return response;
    } catch (e) {
      // ถ้าเป็น email_not_confirmed ให้ลอง sign up อีกครั้งเพื่อ trigger confirmation
      if (e.toString().contains('email_not_confirmed')) {
        debugPrint('Email not confirmed, attempting to resend confirmation...');
        return await signUpWithEmail(email, password);
      }
      rethrow;
    }
  }

  // Login ด้วยเบอร์โทรศัพท์
  static Future<AuthResponse> signInWithPhone(
    String phone,
    String password,
  ) async {
    try {
      // ใช้ phone เป็น email (เพราะ Supabase ยังไม่รองรับ phone login โดยตรง)
      final email = '$phone@treezoo.app';
      return await signInWithEmail(email, password);
    } catch (e) {
      debugPrint('Phone login error: $e');
      rethrow;
    }
  }

  static Future<AuthResponse> signUpWithEmail(
    String email,
    String password, {
    Map<String, dynamic>? data,
  }) async {
    try {
      debugPrint('Signing up with email: $email');
      debugPrint('User data: $data');

      final response = await client.auth.signUp(
        email: email,
        password: password,
        data: data,
      );

      debugPrint('Sign up response: ${response.user?.id}');
      debugPrint('Sign up session: ${response.session?.accessToken}');

      // ถ้าสำเร็จแต่ยังไม่มี session แสดงว่าต้อง confirm email
      if (response.user != null && response.session == null) {
        debugPrint('User created but email confirmation required');
      }

      return response;
    } catch (e) {
      debugPrint('Sign up error: $e');
      rethrow;
    }
  }

  // สมัครด้วยเบอร์โทรศัพท์
  static Future<AuthResponse> signUpWithPhone(
    String phone,
    String password, {
    Map<String, dynamic>? data,
  }) async {
    try {
      // ใช้ phone เป็น email (เพราะ Supabase ยังไม่รองรับ phone signup โดยตรง)
      final email = '$phone@treezoo.app';
      return await signUpWithEmail(email, password, data: data);
    } catch (e) {
      debugPrint('Phone signup error: $e');
      rethrow;
    }
  }

  static Future<void> signOut() async {
    await client.auth.signOut();
  }

  static User? get currentUser => client.auth.currentUser;

  // Database methods
  static Future<List<Map<String, dynamic>>> getUsers() async {
    final response = await client.from('users').select();
    return response;
  }

  static Future<void> insertUser(Map<String, dynamic> userData) async {
    await client.from('users').insert(userData);
  }

  // OTP Methods
  static Future<bool> sendOTPToPhone(String phone) async {
    try {
      await client.auth.signInWithOtp(phone: phone);
      debugPrint('OTP sent to $phone');
      return true;
    } catch (e) {
      debugPrint('OTP send error: $e');
      return false;
    }
  }

  static Future<AuthResponse> verifyOTPAndCreateAccount({
    required String phone,
    required String token,
    required String username,
    Map<String, dynamic>? additionalData,
  }) async {
    try {
      // Verify OTP โดยตรง ไม่ต้องสร้าง email
      final response = await client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.sms,
      );

      // ถ้าสำเร็จ ให้อัพเดทข้อมูลผู้ใช้
      if (response.user != null) {
        await client.auth.updateUser(
          UserAttributes(
            data: {
              'username': username,
              'phone': phone,
              'signup_method': 'phone_otp',
              'phone_only': true,
              ...?additionalData,
            },
          ),
        );
      }

      return response;
    } catch (e) {
      debugPrint('OTP verification error: $e');
      rethrow;
    }
  }

  static Future<AuthResponse> signUpWithPhoneOTP({
    required String phone,
    required String username,
    required String password,
    Map<String, dynamic>? additionalData,
  }) async {
    try {
      // สร้าง email จากเบอร์โทรศัพท์
      final email = '$phone@treezoo.app';

      final response = await client.auth.signUp(
        email: email,
        password: password,
        data: {
          'username': username,
          'phone': phone,
          'signup_method': 'phone_otp',
          'phone_only': true,
          ...?additionalData,
        },
      );

      return response;
    } catch (e) {
      debugPrint('Phone OTP signup error: $e');
      rethrow;
    }
  }

  static Future<AuthResponse> signInWithPhoneOTP({
    required String phone,
    required String password,
  }) async {
    try {
      final email = '$phone@treezoo.app';
      return await signInWithEmail(email, password);
    } catch (e) {
      debugPrint('Phone OTP login error: $e');
      rethrow;
    }
  }

  // =============================================
  // Last POS Zone Management (จดจำโซนล่าสุดของพนักงาน)
  // =============================================

  /// ดึงโซน POS ล่าสุดของผู้ใช้
  static Future<Map<String, dynamic>?> getLastPosZone(String userId) async {
    try {
      final response = await client
          .from('users')
          .select('last_pos_zone_id, zone:restaurant_zones(*)')
          .eq('id', userId)
          .maybeSingle();

      if (response == null || response['last_pos_zone_id'] == null) {
        return null;
      }

      return {
        'zone_id': response['last_pos_zone_id'],
        'zone': response['zone'],
      };
    } catch (e) {
      debugPrint('Error getting last POS zone: $e');
      return null;
    }
  }

  /// บันทึกโซน POS ล่าสุดของผู้ใช้
  static Future<bool> saveLastPosZone(String userId, String zoneId) async {
    try {
      await client
          .from('users')
          .update({'last_pos_zone_id': zoneId})
          .eq('id', userId);
      return true;
    } catch (e) {
      debugPrint('Error saving last POS zone: $e');
      return false;
    }
  }
}
