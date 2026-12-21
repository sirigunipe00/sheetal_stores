import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:sheetal_stores/firebase_options.dart';
import 'package:sheetal_stores/services/buzzer_service.dart';
import 'package:sheetal_stores/services/store_repository.dart';
import 'package:sheetal_stores/state/store_session.dart';

/// Background isolate — one local alert + looping in-app store buzzer.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await StoreOrderAlertService.instance.init();

    final data = message.data;
    final type = data['type']?.toString();
    if (type != null && type != 'store_order') return;

    // Local alarm notification keeps sounding until Accept/Reject cancels it.
    await StoreOrderAlertService.instance.showFromRemote(
      message,
      startInAppBuzzer: false,
    );
  } catch (e) {
    debugPrint('[FCM background] $e');
  }
}

/// Local notification channel + display helpers for store order pushes.
class StoreOrderAlertService {
  StoreOrderAlertService._();
  static final StoreOrderAlertService instance = StoreOrderAlertService._();

  /// New id required — Android never updates sound on an existing channel.
  static const channelId = 'store_orders_alert_v2';
  static const _notifIdBase = 82001;

  final _plugin = FlutterLocalNotificationsPlugin();
  final Set<String> _recentOrderIds = {};
  final Set<String> _activeOrderIds = {};
  bool _ready = false;
  void Function(String orderId)? onOpenOrder;

  Future<void> init() async {
    if (_ready) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
        onDidReceiveNotificationResponse: (response) {
          final orderId = response.payload?.trim() ?? '';
          if (orderId.isEmpty) return;
          onOpenOrder?.call(orderId);
        },
      );

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.createNotificationChannel(
        AndroidNotificationChannel(
          channelId,
          'Store order alerts',
          description: 'Loops the store buzzer until the order is accepted',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          sound: const RawResourceAndroidNotificationSound('store_buzzer'),
          vibrationPattern: Int64List.fromList(
            [0, 800, 400, 800, 400, 800, 400, 1000],
          ),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('[StoreOrderAlert] init failed: $e');
    }
  }

  Future<String?> takeLaunchOrderId() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    final id = details!.notificationResponse?.payload?.trim() ?? '';
    return id.isEmpty ? null : id;
  }

  Future<void> showFromRemote(
    RemoteMessage message, {
    bool startInAppBuzzer = true,
  }) async {
    final data = message.data;
    final type = data['type']?.toString();
    if (type != null && type != 'store_order') return;

    final orderId = data['order_id']?.toString() ?? '';
    if (orderId.isEmpty) return;

    final title = data['title']?.toString().trim().isNotEmpty == true
        ? data['title']!.toString().trim()
        : (message.notification?.title?.trim().isNotEmpty == true
            ? message.notification!.title!.trim()
            : 'New store order');
    final body = data['body']?.toString().trim().isNotEmpty == true
        ? data['body']!.toString().trim()
        : (message.notification?.body?.trim().isNotEmpty == true
            ? message.notification!.body!.trim()
            : 'A customer placed an order. Open the app to accept.');

    await showOrderAlert(
      orderId: orderId,
      title: title,
      body: body,
      startInAppBuzzer: startInAppBuzzer,
    );
  }

  Future<void> showOrderAlert({
    required String orderId,
    required String title,
    required String body,
    bool startInAppBuzzer = true,
  }) async {
    if (!_ready) await init();
    if (!_markFresh(orderId)) {
      if (startInAppBuzzer) unawaited(BuzzerService.instance.start());
      return;
    }

    final id = _notifIdFor(orderId);
    _activeOrderIds.add(orderId);

    // FLAG_INSISTENT (4): Android repeats the buzzer until this notification
    // is cancelled on Accept or Reject — including when the app is closed.
    final android = AndroidNotificationDetails(
      channelId,
      'Store order alerts',
      channelDescription: 'Repeats the store buzzer until the order is handled',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      ongoing: true,
      autoCancel: false,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      sound: const RawResourceAndroidNotificationSound('store_buzzer'),
      additionalFlags: Int32List.fromList(const [4]),
      vibrationPattern: Int64List.fromList(
        [0, 800, 400, 800, 400, 800, 400, 1000],
      ),
      ticker: 'New Sheetal store order',
    );
    const ios = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(android: android, iOS: ios),
      payload: orderId,
    );

    // In-app loop only while the process is open. Closed-app ringing is the
    // insistent notification above, which Accept/Reject cancels.
    if (startInAppBuzzer) {
      await BuzzerService.instance.start();
    }
  }

  Future<void> cancelOrderAlert(String orderId) async {
    if (orderId.isEmpty) return;
    _activeOrderIds.remove(orderId);
    _recentOrderIds.remove(orderId);
    try {
      await _plugin.cancel(_notifIdFor(orderId));
    } catch (_) {}
    // Also clear any leftover system notifications for this session.
    if (_activeOrderIds.isEmpty) {
      try {
        await _plugin.cancelAll();
      } catch (_) {}
    }
  }

  Future<void> cancelAllOrderAlerts() async {
    _activeOrderIds.clear();
    _recentOrderIds.clear();
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  int _notifIdFor(String orderId) =>
      _notifIdBase + (orderId.hashCode.abs() % 5000);

  bool _markFresh(String orderId) {
    if (_recentOrderIds.contains(orderId)) return false;
    _recentOrderIds.add(orderId);
    Timer(const Duration(seconds: 90), () => _recentOrderIds.remove(orderId));
    return true;
  }
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  final _messaging = FirebaseMessaging.instance;
  final _repo = StoreRepository();
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );
      await StoreOrderAlertService.instance.init();
      _ready = true;
    } catch (e) {
      debugPrint('[FCM] init failed: $e');
    }
  }

  void attach(StoreSession session) {
    _foregroundSub?.cancel();
    _openedSub?.cancel();

    StoreOrderAlertService.instance.onOpenOrder = (orderId) {
      unawaited(session.handlePushOrder(orderId));
    };

    _foregroundSub = FirebaseMessaging.onMessage.listen((message) async {
      await StoreOrderAlertService.instance.showFromRemote(message);
      unawaited(session.refresh());
      final orderId = _orderIdOf(message);
      if (orderId != null) {
        unawaited(session.handlePushOrder(orderId, forceIncoming: true));
      }
    });

    _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final orderId = _orderIdOf(message);
      if (orderId == null) return;
      unawaited(session.handlePushOrder(orderId, forceIncoming: true));
    });

    unawaited(() async {
      final launch = await StoreOrderAlertService.instance.takeLaunchOrderId();
      if (launch != null) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        await session.handlePushOrder(launch, forceIncoming: true);
        return;
      }
      final initial = await _messaging.getInitialMessage();
      final orderId = _orderIdOf(initial);
      if (orderId == null) return;
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await session.handlePushOrder(orderId, forceIncoming: true);
    }());
  }

  Future<void> syncToken(String accountId) async {
    if (!_ready) await init();
    if (!_ready) return;

    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        criticalAlert: true,
      );
      final allowed =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!allowed && Platform.isIOS) {
        debugPrint('[FCM] notification permission denied');
        return;
      }

      final token = await _messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _repo.saveFcmToken(token);
        debugPrint('[FCM] token saved for $accountId');
      }

      await _tokenSub?.cancel();
      _tokenSub = _messaging.onTokenRefresh.listen((fresh) async {
        await _repo.saveFcmToken(fresh);
      });
    } catch (e) {
      debugPrint('[FCM] syncToken failed: $e');
    }
  }

  Future<void> clearToken() async {
    try {
      await _repo.saveFcmToken(null);
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint('[FCM] clearToken failed: $e');
    }
  }

  String? _orderIdOf(RemoteMessage? message) {
    if (message == null) return null;
    final data = message.data;
    final type = data['type']?.toString();
    if (type != null && type != 'store_order') return null;
    final id = data['order_id']?.toString();
    if (id == null || id.isEmpty) return null;
    return id;
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
  }
}
