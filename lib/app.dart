import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/app_responsive.dart';
import 'package:sheetal_stores/core/app_theme.dart';
import 'package:sheetal_stores/features/admin/presentation/admin_shell.dart';
import 'package:sheetal_stores/screens/auth_screen.dart';
import 'package:sheetal_stores/screens/shell_screen.dart';
import 'package:sheetal_stores/screens/splash_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/state/store_session.dart';

class SheetalStoresApp extends StatelessWidget {
  const SheetalStoresApp({super.key, required this.session});

  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      session: session,
      child: MaterialApp(
        title: 'Sheetal Store',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        builder: (context, child) => DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.pageGradient),
          child: AppResponsive.wrapApp(context, child),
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
