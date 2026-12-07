import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';

/// Sign in / Join screen — mirrors the website's auth tabs
/// (web: src/Components/authtabs/authtabs.tsx) and the sign-in page:
/// email + password, JOIN (register), Forgot password?, and
/// CONTINUE WITH GOOGLE / FACEBOOK / APPLE (opened in the browser,
/// same OAuth URLs the website uses: /auth/<provider>?next=/home).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _loginEmail = TextEditingController();
  final _loginPassword = TextEditingController();
  final _regFirst = TextEditingController();
  final _regLast = TextEditingController();
  final _regEmail = TextEditingController();
  final _regPassword = TextEditingController();
  final _regPosition = TextEditingController();
  final _verifyEmail = TextEditingController();
  final _verifyCode = TextEditingController();
  final _forgotEmail = TextEditingController();

  bool _obscure = true;
  bool _verifying = false;
  bool _forgotMode = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _loginEmail.dispose();
    _loginPassword.dispose();
    _regFirst.dispose();
    _regLast.dispose();
    _regEmail.dispose();
    _regPassword.dispose();
    _regPosition.dispose();
    _verifyEmail.dispose();
    _verifyCode.dispose();
    _forgotEmail.dispose();
    super.dispose();
  }

  Future<void> _social(String provider) async {
    final url = Uri.parse(
        '${ApiClient.productionBaseUrl}/auth/$provider?next=/home');
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open browser')),
        );
      }
    }
  }

  Future<void> _doLogin() async {
    final auth = context.read<AuthService>();
    final ok = await auth.login(_loginEmail.text, _loginPassword.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pushReplacementNamed(context, Routes.home);
    } else if ((auth.error ?? '').toLowerCase().contains('verif')) {
      setState(() {
        _verifying = true;
        _verifyEmail.text = _loginEmail.text;
      });
    }
  }

  Future<void> _doRegister() async {
    final auth = context.read<AuthService>();
    final ok = await auth.register({
      'firstName': _regFirst.text.trim(),
      'lastName': _regLast.text.trim(),
      'email': _regEmail.text.trim(),
      'password': _regPassword.text,
      if (_regPosition.text.trim().isNotEmpty)
        'position': _regPosition.text.trim(),
    });
    if (!mounted) return;
    if (ok) {
      Navigator.pushReplacementNamed(context, Routes.home);
    } else {
      setState(() {
        _verifying = true;
        _verifyEmail.text = _regEmail.text;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              const Text(
                'CHAMPION\nFOOTBALLER',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Anton',
                  fontSize: 44,
                  height: 1.05,
                  color: AppColors.text,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Create Matches. Track Performance.\nClaim Bragging Rights.',
                textAlign: TextAlign.center,
                style: AppText.dim,
              ),
              const SizedBox(height: 28),
              if (auth.error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.error.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppColors.error.withOpacity(0.4)),
                  ),
                  child: Text(auth.error!,
                      style: const TextStyle(color: AppColors.error)),
                ),
              if (_verifying) ...[
                _verifyCard(auth),
              ] else if (_forgotMode) ...[
                _forgotCard(auth),
              ] else ...[
                TabBar(
                  controller: _tabs,
                  labelColor: AppColors.text,
                  unselectedLabelColor: AppColors.textMuted,
                  indicatorColor: AppColors.primary,
                  labelStyle: const TextStyle(
                      fontFamily: AppTheme.fontFamily,
                      fontWeight: FontWeight.w800),
                  tabs: const [
                    Tab(text: 'SIGN IN'),
                    Tab(text: 'JOIN'),
                  ],
                ),
                SizedBox(
                  height: 360,
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _loginTab(auth),
                      _registerTab(auth),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              const Row(
                children: [
                  Expanded(child: Divider(color: AppColors.border)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text('OR CONTINUE WITH', style: AppText.smallDim),
                  ),
                  Expanded(child: Divider(color: AppColors.border)),
                ],
              ),
              const SizedBox(height: 16),
              _socialButton('GOOGLE', Icons.g_mobiledata, () => _social('google')),
              const SizedBox(height: 10),
              _socialButton(
                  'FACEBOOK', Icons.facebook, () => _social('facebook')),
              const SizedBox(height: 10),
              _socialButton('APPLE', Icons.apple, () => _social('apple')),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => setState(() => _forgotMode = !_forgotMode),
                child: Text(_forgotMode ? 'BACK TO SIGN IN' : 'Forgot password?'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loginTab(AuthService auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        TextField(
          controller: _loginEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
              labelText: 'Email address', hintText: 'you@example.com'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _loginPassword,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'Password',
            suffixIcon: IconButton(
              icon: Icon(
                  _obscure ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: auth.busy ? null : _doLogin,
          child: auth.busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Text('SIGN IN'),
        ),
      ],
    );
  }

  Widget _registerTab(AuthService auth) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _regFirst,
                  decoration:
                      const InputDecoration(labelText: 'First name'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _regLast,
                  decoration: const InputDecoration(labelText: 'Last name'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _regEmail,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email address'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _regPassword,
            obscureText: _obscure,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _regPosition,
            decoration: const InputDecoration(
                labelText: 'Position (optional)',
                hintText: 'e.g. Striker, Midfielder'),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: auth.busy ? null : _doRegister,
            child: auth.busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('JOIN'),
          ),
        ],
      ),
    );
  }

  Widget _verifyCard(AuthService auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Verify your email',
            style: AppText.sectionTitle, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        const Text(
          'Enter the verification code sent to your email.',
          style: AppText.dim,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _verifyEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email address'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _verifyCode,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Verification code'),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: auth.busy
              ? null
              : () async {
                  final ok = await auth.verifyRegistration(
                      _verifyEmail.text, _verifyCode.text);
                  if (mounted && ok) {
                    Navigator.pushReplacementNamed(context, Routes.home);
                  }
                },
          child: const Text('VERIFY'),
        ),
        TextButton(
          onPressed: () {
            auth.resendVerification(_verifyEmail.text);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Verification code re-sent')),
            );
          },
          child: const Text('Resend code'),
        ),
        TextButton(
          onPressed: () => setState(() => _verifying = false),
          child: const Text('Back'),
        ),
      ],
    );
  }

  Widget _forgotCard(AuthService auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Reset password',
            style: AppText.sectionTitle, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        const Text(
          'We will email you a reset code.',
          style: AppText.dim,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _forgotEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email address'),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () async {
            final ok =
                await auth.requestPasswordReset(_forgotEmail.text);
            if (mounted && ok) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('Reset code sent — check your email')),
              );
              setState(() => _forgotMode = false);
            }
          },
          child: const Text('SEND RESET CODE'),
        ),
      ],
    );
  }

  Widget _socialButton(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: AppColors.text),
      label: Text(label,
          style: const TextStyle(
              color: AppColors.text, fontWeight: FontWeight.w700)),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.border),
        backgroundColor: AppColors.surface2,
        padding: const EdgeInsets.symmetric(vertical: 13),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
