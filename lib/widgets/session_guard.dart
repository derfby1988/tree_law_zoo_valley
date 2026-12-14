import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// S-8: Session timeout manager for sensitive pages (POS, HR, EOD, etc.)
/// Locks the screen after 15 minutes of inactivity.
/// Requires manager PIN to unlock.
class SessionGuard extends StatefulWidget {
  final Widget child;
  final Duration timeout;
  final String lockTitle;

  const SessionGuard({
    super.key,
    required this.child,
    this.timeout = const Duration(minutes: 15),
    this.lockTitle = 'หน้าจอถูกล็อค',
  });

  @override
  State<SessionGuard> createState() => _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard>
    with WidgetsBindingObserver {
  DateTime? _lastActivity;
  bool _isLocked = false;
  final _pinController = TextEditingController();
  bool _isVerifying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastActivity = DateTime.now();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkTimeout();
    } else if (state == AppLifecycleState.paused) {
      _lastActivity = DateTime.now();
    }
  }

  void _onUserActivity() {
    _lastActivity = DateTime.now();
  }

  void _checkTimeout() {
    if (_lastActivity == null) return;
    final elapsed = DateTime.now().difference(_lastActivity!);
    if (elapsed >= widget.timeout && !_isLocked) {
      setState(() => _isLocked = true);
    }
  }

  Future<void> _unlockWithPin() async {
    if (_pinController.text.trim().isEmpty) return;

    setState(() => _isVerifying = true);

    try {
      final currentUser = Supabase.instance.client.auth.currentUser;
      if (currentUser == null) {
        _resetLock();
        return;
      }

      final result = await Supabase.instance.client.rpc(
        'verify_manager_pin',
        params: {
          'input_user_id': currentUser.id,
          'input_pin': _pinController.text.trim(),
        },
      );

      if (result != null && result is List && result.isNotEmpty) {
        final row = result.first as Map<String, dynamic>;
        final success = row['success'] as bool? ?? false;
        if (success) {
          _resetLock();
        } else {
          final isLocked = row['is_locked'] as bool? ?? false;
          final remaining = row['remaining_attempts'] as int? ?? 0;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isLocked
                      ? 'PIN ถูกล็อคชั่วคราว กรุณารอสักครู่'
                      : 'PIN ไม่ถูกต้อง (เหลือ $remaining ครั้ง)',
                ),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('SessionGuard unlock error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('เกิดข้อผิดพลาดในการตรวจสอบ PIN'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  void _resetLock() {
    setState(() {
      _isLocked = false;
      _lastActivity = DateTime.now();
      _pinController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Check timeout on every build
    _checkTimeout();

    if (_isLocked) {
      return _buildLockScreen();
    }

    return Listener(
      onPointerDown: (_) => _onUserActivity(),
      onPointerMove: (_) => _onUserActivity(),
      onPointerUp: (_) => _onUserActivity(),
      child: widget.child,
    );
  }

  Widget _buildLockScreen() {
    return Scaffold(
      backgroundColor: Colors.black87,
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 64, color: Colors.white70),
              const SizedBox(height: 24),
              Text(
                widget.lockTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'กรุณาใส่รหัสผ่านผู้จัดการ (PIN) เพื่อปลดล็อค',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'PIN',
                  labelStyle: const TextStyle(color: Colors.white70),
                  prefixIcon: const Icon(
                    Icons.admin_panel_settings_outlined,
                    color: Colors.white70,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white30),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.blue),
                  ),
                  filled: true,
                  fillColor: Colors.white10,
                ),
                style: const TextStyle(color: Colors.white),
                onSubmitted: (_) => _unlockWithPin(),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isVerifying ? null : _unlockWithPin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isVerifying
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'ปลดล็อค',
                          style: TextStyle(fontSize: 16, color: Colors.white),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
