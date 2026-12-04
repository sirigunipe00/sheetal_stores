import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/app_responsive.dart';
import 'package:sheetal_stores/core/app_theme.dart';
import 'package:sheetal_stores/core/auth_redirect.dart';
import 'package:sheetal_stores/features/admin/presentation/admin_shell.dart';
import 'package:sheetal_stores/screens/auth_screen.dart';
import 'package:sheetal_stores/screens/shell_screen.dart';
import 'package:sheetal_stores/screens/splash_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/state/store_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SheetalStoresApp extends StatefulWidget {
  const SheetalStoresApp({super.key, required this.session});

  final StoreSession session;

  @override
  State<SheetalStoresApp> createState() => _SheetalStoresAppState();
}

class _SheetalStoresAppState extends State<SheetalStoresApp> {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _attachAuthListener();
  }

  void _onSessionChanged() {
    if (_authSub == null) {
      _attachAuthListener();
    }
  }

  void _attachAuthListener() {
    if (_authSub != null) return;
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.passwordRecovery &&
            PasswordRecoveryGate.shouldOpenReset) {
          PasswordRecoveryGate.activate();
          widget.session.refreshUi();
        }
      });
    } catch (_) {
      // Supabase not ready yet; retry when session notifies after boot.
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      session: widget.session,
      child: MaterialApp(
        title: 'Sheetal Store',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarColor: Colors.white,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: AppColors.pageGradient),
            child: AppResponsive.wrapApp(context, child),
          ),
        ),
        home: const RootScreen(),
      ),
    );
  }
}

class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  static const _minSplash = Duration(milliseconds: 900);
  bool _splashDone = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_minSplash, () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final Widget screen;
    if (session.booting || !_splashDone) {
      screen = const SplashScreen(key: ValueKey('splash'));
    } else if (PasswordRecoveryGate.isActive) {
      screen = const AuthScreen(
        key: ValueKey('auth-reset'),
        initialMode: AuthMode.resetPassword,
      );
    } else if (session.userId == null) {
      screen = const AuthScreen(key: ValueKey('auth'));
    } else if (session.isAdmin) {
      screen = const AdminShell(key: ValueKey('admin'));
    } else if (session.account != null) {
      screen = const ShellScreen(key: ValueKey('shell'));
    } else {
      screen = const AuthScreen(key: ValueKey('auth'));
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: screen,
    );
  }
}
