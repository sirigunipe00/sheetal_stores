import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:sheetal_stores/app.dart';
import 'package:sheetal_stores/core/supabase_config.dart';
import 'package:sheetal_stores/firebase_options.dart';
import 'package:sheetal_stores/services/push_service.dart';
import 'package:sheetal_stores/state/store_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = StoreSession();
  runApp(SheetalStoresApp(session: session));
  unawaited(_bootstrap(session));
}

Future<void> _bootstrap(StoreSession session) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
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
    );
  } catch (error) {
    session.failBoot(error);
    return;
  }

  PushService.instance.attach(session);
  await session.restore();
}
