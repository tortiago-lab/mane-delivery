import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Identificador aleatório local: não usa conta, e-mail, IP ou fingerprint.
class MenuVisitService {
  static Future<void>? _pending;

  static Future<void> record(String restaurantId) async {
    // Serializa a criação do identificador em navegações simultâneas.
    final previous = _pending;
    final current = () async {
      if (previous != null) await previous;
      await _record(restaurantId);
    }();
    _pending = current;
    await current;
    if (identical(_pending, current)) _pending = null;
  }

  static Future<void> _record(String restaurantId) async {
    if (restaurantId.isEmpty) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      var visitor = preferences.getString('menu_visitor_id_$restaurantId');
      if (visitor == null) {
        final random = Random.secure();
        visitor = List.generate(16, (_) => random.nextInt(256)
            .toRadixString(16).padLeft(2, '0')).join();
        await preferences.setString('menu_visitor_id_$restaurantId', visitor);
      }
      final now = DateTime.now().toUtc().subtract(const Duration(hours: 3));
      final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final marker = 'menu_visit_day_$restaurantId';
      if (preferences.getString(marker) == day) return;
      await FirebaseFirestore.instance
          .collection('restaurant_menu_visits').doc(restaurantId)
          .collection('visits').doc('${day}_$visitor').set({
        'visitorId': visitor,
        'day': day,
        'visitedAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 8));
      await preferences.setString(marker, day);
    } catch (error) {
      // Telemetria não deve impedir a abertura do cardápio.
      if (kDebugMode) debugPrint('Não foi possível registrar visita: $error');
    }
  }
}
