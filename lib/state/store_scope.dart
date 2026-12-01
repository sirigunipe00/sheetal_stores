import 'package:flutter/widgets.dart';
import 'package:sheetal_stores/state/store_session.dart';

class StoreScope extends InheritedNotifier<StoreSession> {
  const StoreScope({
    super.key,
    required StoreSession session,
    required super.child,
  }) : super(notifier: session);

  static StoreSession of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'StoreScope is missing');
    return scope!;
  }

  static StoreSession? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<StoreScope>()?.notifier;
  }
}
