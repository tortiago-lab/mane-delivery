import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PendingInfinitePayIdentity {
  const PendingInfinitePayIdentity(this.orderId, this.createdAt);
  final String orderId;
  final DateTime createdAt;
}

enum PendingInfinitePayState { missing, pending, completed }

/// Retains the same order across a browser refresh. This is a local recovery
/// hint only; server ownership, cart prices and payments remain authoritative.
class PendingInfinitePayOrderStore {
  const PendingInfinitePayOrderStore(this.preferences);
  final SharedPreferences preferences;

  Future<PendingInfinitePayIdentity> reserve({
    required String uid,
    required String restaurantId,
    required String cartSignature,
    required String Function() createOrderId,
    required Future<PendingInfinitePayState> Function(String) checkServer,
    required DateTime now,
    String namespace = 'infinitepay',
  }) async {
    final key = '${namespace}_pending_${uid}_$restaurantId';
    // Also refresh plugin's cache after another browser tab changes it.
    await preferences.reload();
    final raw = preferences.getString(key);
    if (raw != null) {
      Map<String, dynamic>? saved;
      try {
        final value = jsonDecode(raw);
        if (value is Map<String, dynamic>) saved = value;
      } on FormatException {
        /* Ignore corrupt local cache, not server state. */
      }
      if (saved?['signature'] == cartSignature) {
        final id = saved?['orderId'];
        final date = DateTime.tryParse(saved?['createdAt']?.toString() ?? '');
        if (id is String &&
            RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id) &&
            date != null) {
          // Network/permission errors deliberately propagate: an unknown result
          // must not silently generate another order and payment link.
          final state = await checkServer(id);
          if (state != PendingInfinitePayState.completed) {
            return PendingInfinitePayIdentity(id, date);
          }
        }
      }
    }
    final id = createOrderId();
    final stored = await preferences.setString(
      key,
      jsonEncode({
        'signature': cartSignature,
        'orderId': id,
        'createdAt': now.toIso8601String(),
      }),
    );
    if (!stored) {
      throw StateError('Não foi possível guardar a tentativa de pagamento.');
    }
    return PendingInfinitePayIdentity(id, now);
  }
}
