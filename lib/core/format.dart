String rupees(num value) => '₹${value.round()}';

String greetingForNow() {
  final hour = DateTime.now().hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

String formatWhen(DateTime time) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final local = time.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final suffix = local.hour >= 12 ? 'PM' : 'AM';
  return '${local.day} ${months[local.month - 1]}, $hour:$minute $suffix';
}

String placedAgo(DateTime time, [DateTime? now]) {
  final diff = (now ?? DateTime.now()).difference(time.toLocal());
  if (diff.inSeconds < 60) return 'Placed just now';
  if (diff.inMinutes < 60) return 'Placed ${diff.inMinutes} min ago';
  if (diff.inHours < 24) return 'Placed ${diff.inHours}h ago';
  return 'Placed ${formatWhen(time)}';
}

String clock(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final minutes = (safe ~/ 60).toString().padLeft(2, '0');
  final seconds = (safe % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String explainError(Object error) {
  final raw = error.toString();
  final lower = raw.toLowerCase();
  if (_isConnectionError(lower)) return 'Connection error';
  if (lower.contains('invalid login') || lower.contains('invalid credentials')) {
    return 'Wrong email or password.';
  }
  if (lower.contains('already registered') ||
      lower.contains('already been registered')) {
    return 'This email is already registered. Log in instead.';
  }
  if (lower.contains('store code') || lower.contains('no active store')) {
    return 'That store code was not found. Use the code from your store, such as HYD-CENTRAL.';
  }
  if (lower.contains('not linked to a store')) {
    return 'This login is not linked to a store yet.';
  }
  final postgrest = RegExp(r'message:\s*([^,}]+)').firstMatch(raw);
  if (postgrest != null) {
    final message = postgrest.group(1)!.trim();
    if (_isConnectionError(message.toLowerCase())) return 'Connection error';
    return message;
  }
  return raw.replaceFirst(RegExp(r'^[A-Za-z]+Exception:\s*'), '');
}

bool _isConnectionError(String lower) {
  return lower.contains('handshake') ||
      lower.contains('socket') ||
      lower.contains('failed host lookup') ||
      lower.contains('clientexception') ||
      lower.contains('connection terminated') ||
      lower.contains('connection closed') ||
      lower.contains('connection reset') ||
      lower.contains('network') ||
      lower.contains('timed out') ||
      lower.contains('timeout');
}
