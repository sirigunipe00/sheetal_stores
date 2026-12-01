import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/store_auth_scaffold.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final password = _password.text;
    String? error;
    if (!email.contains('@')) {
      error = 'Enter the store email.';
    } else if (password.length < 6) {
      error = 'Password must be at least 6 characters.';
    }
    setState(() => _error = error);
    if (error != null) return;
    try {
      await StoreScope.of(context).login(email: email, password: password);
    } catch (failure) {
      if (!mounted) return;
      setState(() => _error = StoreScope.of(context).error ?? failure.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    return StoreAuthScaffold(
      badge: 'STORE ORDER DESK',
      title: 'Sheetal Store',
      subtitle: 'Sign in with the store credentials provided by admin.',
      footer: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.admin_panel_settings_outlined, size: 16, color: AppColors.muted),
          SizedBox(width: 6),
          Text(
            'Need access? Contact Sheetal Admin.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Store sign in',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.plum,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Use the email and password issued for your store.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Store email',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: _hidePassword,
            onSubmitted: (_) => _login(),
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _hidePassword = !_hidePassword),
                icon: Icon(
                  _hidePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            AuthErrorBanner(message: _error!),
          ],
          const SizedBox(height: 18),
          AuthPrimaryButton(
            label: 'Sign in',
            icon: Icons.login_rounded,
            busy: session.busy,
            onPressed: _login,
          ),
        ],
      ),
    );
  }
}
