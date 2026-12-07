import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Admin sign in — mirrors the website (web: src/app/admin/login/page.tsx).
///
/// Signs in with the normal auth API (POST /auth/login) and then checks
/// the user is an admin: `isAdmin == true` or role `ADMIN` /
/// `SUPER_ADMIN` (read from GET /auth/status, like the website's
/// `user.isAdmin` / `user.role` check). On success the admin session
/// continues to the Admin Dashboard. A non-admin account gets an error
/// and is signed straight back out, so no half-admin session is left.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _checking = true;
  bool _signingIn = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkExistingSession();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// The website skips the login form when an admin token is already
  /// stored; here an existing signed-in admin goes straight to the
  /// dashboard.
  Future<void> _checkExistingSession() async {
    final auth = context.read<AuthService>();
    if (auth.isLoggedIn) {
      final isAdmin = await _isCurrentUserAdmin();
      if (!mounted) return;
      if (isAdmin) {
        Navigator.pushReplacementNamed(context, Routes.adminDashboard);
        return;
      }
    }
    if (mounted) setState(() => _checking = false);
  }

  Future<bool> _isCurrentUserAdmin() async {
    final api = context.read<ApiClient>();
    final auth = context.read<AuthService>();
    try {
      final data = await api.get('/auth/status');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final user = map['user'] is Map
          ? Map<String, dynamic>.from(map['user'] as Map)
          : <String, dynamic>{};
      final role = (user['role'] ?? auth.user?.role ?? '').toString();
      return user['isAdmin'] == true ||
          role == 'ADMIN' ||
          role == 'SUPER_ADMIN';
    } catch (_) {
      final role = auth.user?.role ?? '';
      return role == 'ADMIN' || role == 'SUPER_ADMIN';
    }
  }

  Future<void> _signIn() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please enter your email and password.');
      return;
    }
    setState(() {
      _signingIn = true;
      _error = null;
    });
    final auth = context.read<AuthService>();
    final ok = await auth.login(email, password);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _error = auth.error ?? 'Login failed. Please try again.';
        _signingIn = false;
      });
      return;
    }
    final isAdmin = await _isCurrentUserAdmin();
    if (!mounted) return;
    if (!isAdmin) {
      await auth.logout();
      if (!mounted) return;
      setState(() {
        _error = 'Access denied. This account is not an admin.';
        _signingIn = false;
      });
      return;
    }
    setState(() => _signingIn = false);
    Navigator.pushReplacementNamed(context, Routes.adminDashboard);
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: LoadingView(message: 'Checking admin session...'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('ADMIN LOGIN')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.admin_panel_settings,
              size: 64,
              color: AppColors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Champion Footballer Admin',
              textAlign: TextAlign.center,
              style: AppText.pageTitle.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 8),
            const Text(
              'Sign in with an admin account to manage the platform.',
              textAlign: TextAlign.center,
              style: AppText.dim,
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'admin@example.com',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                    color: AppColors.textMuted,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onSubmitted: (_) => _signIn(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.error.withOpacity(0.4),
                  ),
                ),
                child: Text(
                  _error!,
                  style: AppText.dim.copyWith(color: AppColors.error),
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _signingIn ? null : _signIn,
              child: _signingIn
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('SIGN IN'),
            ),
          ],
        ),
      ),
    );
  }
}
