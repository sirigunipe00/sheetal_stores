// File generated for Sheetal Store (Firebase project sheetal-1430e).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDi27TALo7Lrc59Nw4uQToxKDVSaLIgIkI',
    appId: '1:449315124193:web:1d75e10a45fe440a1618a0',
    messagingSenderId: '449315124193',
    projectId: 'sheetal-1430e',
    authDomain: 'sheetal-1430e.firebaseapp.com',
    storageBucket: 'sheetal-1430e.firebasestorage.app',
    measurementId: 'G-RM9E49X4FG',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD5_RRVQCO7fmZs09fZXXqybtAV3ITQmeg',
    appId: '1:449315124193:android:48b012f5b592e1581618a0',
    messagingSenderId: '449315124193',
    projectId: 'sheetal-1430e',
    storageBucket: 'sheetal-1430e.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAzLh6dSm0XYqkE5fK9Qe745XVmOtFPhF4',
    appId: '1:449315124193:ios:f313d1ce556848b41618a0',
    messagingSenderId: '449315124193',
    projectId: 'sheetal-1430e',
    storageBucket: 'sheetal-1430e.firebasestorage.app',
    iosBundleId: 'in.easycloud.sheetalStores',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyAzLh6dSm0XYqkE5fK9Qe745XVmOtFPhF4',
    appId: '1:449315124193:ios:f313d1ce556848b41618a0',
    messagingSenderId: '449315124193',
    projectId: 'sheetal-1430e',
    storageBucket: 'sheetal-1430e.firebasestorage.app',
    iosBundleId: 'in.easycloud.sheetalStores',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDi27TALo7Lrc59Nw4uQToxKDVSaLIgIkI',
    appId: '1:449315124193:web:6394dc1939cf452c1618a0',
    messagingSenderId: '449315124193',
    projectId: 'sheetal-1430e',
    authDomain: 'sheetal-1430e.firebaseapp.com',
    storageBucket: 'sheetal-1430e.firebasestorage.app',
    measurementId: 'G-JMJZEQSV8S',
  );
}
