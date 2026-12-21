import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/auth_redirect.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/store_auth_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AuthMode { signIn, forgotPassword, resetPassword }

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    this.initialMode = AuthMode.signIn,
  });

  final AuthMode initialMode;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late AuthMode _mode;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  bool _localBusy = false;
  String? _error;
  String? _info;
  StreamSubscription<AuthState>? _authSub;

  bool get _isForgot => _mode == AuthMode.forgotPassword;
  bool get _isReset => _mode == AuthMode.resetPassword;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    if (_isReset) {
      _info = 'Choose a new password for your store account.';
    }
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (!mounted) return;
        if (data.event == AuthChangeEvent.passwordRecovery &&
            PasswordRecoveryGate.shouldOpenReset) {
          PasswordRecoveryGate.activate();
          setState(() {
            _mode = AuthMode.resetPassword;
            _error = null;
            _info = 'Choose a new password for your store account.';
            _password.clear();
            _confirmPassword.clear();
          });
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _setMode(AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _info = null;
      if (mode != AuthMode.resetPassword) {
        _password.clear();
        _confirmPassword.clear();
      }
    });
  }

  bool _validEmail(String email) {
    final value = email.trim();
    return RegExp(
      r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
    ).hasMatch(value);
  }

  Future<void> _submit() async {
    if (_isForgot) {
      await _updatePasswordDirect();
      return;
    }
    if (_isReset) {
      await _saveNewPassword();
      return;
    }
    await _login();
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final password = _password.text;
    String? error;
    if (!_validEmail(email)) {
      error = 'Enter a valid store email.';
    } else if (password.length < 6) {
      error = 'Password must be at least 6 characters.';
    }
    setState(() {
      _error = error;
      _info = null;
    });
    if (error != null) return;
    try {
      await StoreScope.of(context).login(email: email, password: password);
      PasswordRecoveryGate.markHandled();
    } catch (failure) {
      if (!mounted) return;
      setState(
        () => _error = StoreScope.of(context).error ?? explainError(failure),
      );
    }
  }

  /// Updates this user's password in Supabase Auth. No reset email / link.
  Future<void> _updatePasswordDirect() async {
    final email = _email.text.trim();
    final password = _password.text;
    final confirm = _confirmPassword.text;

    String? error;
    if (!_validEmail(email)) {
      error = 'Please enter a valid email address.';
    } else if (password.length < 6) {
      error = 'Password must be at least 6 characters.';
    } else if (password != confirm) {
      error = 'Passwords do not match.';
    }
    setState(() {
      _error = error;
      _info = null;
    });
    if (error != null) return;

    setState(() => _localBusy = true);

    try {
      final res = await Supabase.instance.client.functions.invoke(
        'store-reset-password',
        body: {
          'email': email,
          'password': password,
        },
      );

      final raw = res.data;
      Map<String, dynamic>? map;
      if (raw is Map) {
        map = Map<String, dynamic>.from(raw);
      } else if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) map = Map<String, dynamic>.from(decoded);
      }

      if (res.status >= 400 || map?['ok'] != true) {
        final msg = map?['error']?.toString() ??
            'Could not update password. Try again or contact admin.';
        if (!mounted) return;
        setState(() => _error = msg);
        return;
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      _password.clear();
      _confirmPassword.clear();
      setState(() {
        _mode = AuthMode.signIn;
        _info = 'Password updated. Sign in with your new password.';
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Password updated. Please sign in.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on FunctionException catch (e) {
      if (!mounted) return;
      final details = e.details;
      String msg = 'Could not update password.';
      if (details is Map && details['error'] != null) {
        msg = details['error'].toString();
      } else if (details is String && details.isNotEmpty) {
        msg = details;
      }
      setState(() => _error = msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = explainError(e));
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  Future<void> _saveNewPassword() async {
    final password = _password.text;
    final confirm = _confirmPassword.text;
    if (password.length < 6) {
      setState(() {
        _error = 'Password must be at least 6 characters.';
        _info = null;
      });
      return;
    }
    if (password != confirm) {
      setState(() {
        _error = 'Passwords do not match.';
        _info = null;
      });
      return;
    }

    setState(() {
      _localBusy = true;
      _error = null;
      _info = null;
    });

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      if (!mounted) return;
      final session = StoreScope.of(context);
      final messenger = ScaffoldMessenger.of(context);
      await session.endPasswordRecovery();

      if (!mounted) return;
      _password.clear();
      _confirmPassword.clear();
      setState(() {
        _mode = AuthMode.signIn;
        _localBusy = false;
        _info =
            'Password updated. Sign in with your email and new password.';
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Password updated. Please sign in.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _error = explainError(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = explainError(e));
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  String get _cardTitle => switch (_mode) {
        AuthMode.forgotPassword => 'Forgot password',
        AuthMode.resetPassword => 'Set new password',
        AuthMode.signIn => 'Sign in',
      };

  String get _cardSubtitle => switch (_mode) {
        AuthMode.forgotPassword =>
          'Enter your store email, then set a new password.',
        AuthMode.resetPassword =>
          'Enter a new password for your store account.',
        AuthMode.signIn => 'Use your store or admin email and password.',
      };

  String get _buttonLabel => switch (_mode) {
        AuthMode.forgotPassword => 'Update password',
        AuthMode.resetPassword => 'Save new password',
        AuthMode.signIn => 'Sign in',
      };

  IconData get _buttonIcon => switch (_mode) {
        AuthMode.forgotPassword => Icons.lock_reset_rounded,
        AuthMode.resetPassword => Icons.lock_reset_rounded,
        AuthMode.signIn => Icons.login_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final busy = session.busy || _localBusy;

    return StoreAuthScaffold(
      badge: 'STORE & ADMIN',
      title: 'Sheetal Store',
      subtitle:
          'Store staff and admin use this app. Customers use Sheetal Ice Cream.',
      footer: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Icon(Icons.admin_panel_settings_outlined,
          //     size: 16, color: AppColors.muted),
          // SizedBox(width: 6),
          // Text(
          //   'Need access? Contact Sheetal Admin.',
          //   style: TextStyle(
          //     color: AppColors.muted,
          //     fontSize: 13,
          //     fontWeight: FontWeight.w600,
          //   ),
          // ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _cardTitle,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.plum,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _cardSubtitle,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          if (!_isReset) ...[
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
          ],
          TextField(
            controller: _password,
            obscureText: _hidePassword,
            textInputAction: (_isForgot || _isReset)
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: (_) {
              if (!_isForgot && !_isReset) _submit();
            },
            decoration: InputDecoration(
              labelText: (_isForgot || _isReset) ? 'New password' : 'Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _hidePassword = !_hidePassword),
                icon: Icon(
                  _hidePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          if (_isForgot || _isReset) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _confirmPassword,
              obscureText: _hideConfirmPassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Confirm new password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(
                    () => _hideConfirmPassword = !_hideConfirmPassword,
                  ),
                  icon: Icon(
                    _hideConfirmPassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
          ],
          if (!_isForgot && !_isReset)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: busy ? null : () => _setMode(AuthMode.forgotPassword),
                child: const Text(
                  'Forgot password?',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 6),
          if (_error != null) ...[
            const SizedBox(height: 6),
            AuthErrorBanner(message: _error!),
          ],
          if (_info != null) ...[
            const SizedBox(height: 6),
            AuthInfoBanner(message: _info!),
          ],
          const SizedBox(height: 18),
          AuthPrimaryButton(
            label: _buttonLabel,
            icon: _buttonIcon,
            busy: busy,
            onPressed: _submit,
          ),
          if (_isForgot || _isReset) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: busy ? null : () => _setMode(AuthMode.signIn),
                child: const Text(
                  'Back to Sign In',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
