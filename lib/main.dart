import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/app.dart';
import 'package:sheetal_stores/core/auth_redirect.dart';
import 'package:sheetal_stores/core/supabase_config.dart';
import 'package:sheetal_stores/firebase_options.dart';
import 'package:sheetal_stores/services/push_service.dart';
import 'package:sheetal_stores/state/store_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Light app backgrounds → dark (black) status-bar icons (time, battery, etc.).
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  final session = StoreSession();
  runApp(SheetalStoresApp(session: session));
  unawaited(_bootstrap(session));
}

Future<void> _bootstrap(StoreSession session) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Must be registered before the app is considered ready so a killed /
    // backgrounded process can still show the order notification.
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase initialization notice: $e');
  }
  try {
    await PushService.instance.init();
  } catch (e) {
    debugPrint('Push init notice: $e');
  }

  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  } catch (error) {
    session.failBoot(error);
    return;
  }

  PushService.instance.attach(session);

  // Catch password-recovery deep links as early as possible (cold start).
  Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    if (data.event == AuthChangeEvent.passwordRecovery &&
        PasswordRecoveryGate.shouldOpenReset) {
      PasswordRecoveryGate.activate();
      session.refreshUi();
    }
  });

  await session.restore();
}
