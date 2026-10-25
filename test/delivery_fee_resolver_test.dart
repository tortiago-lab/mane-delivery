import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/delivery_fee_resolver.dart';

void main() {
  const fees = <String, double>{
    'joao-paulo': 8,
    'saco-grande': 6,
    'monte-verde': 0,
  };

  test(
    'applies the registered neighborhood rate regardless of accents and case',
    () {
      final key = DeliveryFeeResolver.findNeighborhoodKey(
        fees,
        '  JOÃO PAULO  ',
      );
      expect(key, 'joao-paulo');
      expect(fees[key], 8);
    },
  );

  test(
    'profile spaces and restaurant separators identify the same neighborhood',
    () {
      final key = DeliveryFeeResolver.findNeighborhoodKey(
        fees,
        'Saco   Grande',
      );
      expect(fees[key], 6);
    },
  );

  test('uses original keys even when restaurant keys contain accents', () {
    const accented = {'João Paulo': 9.0};
    final key = DeliveryFeeResolver.findNeighborhoodKey(accented, 'joao_paulo');
    expect(key, 'João Paulo');
    expect(accented[key], 9);
  });

  test('configured free delivery is a valid match', () {
    final key = DeliveryFeeResolver.findNeighborhoodKey(fees, 'Monte Verde');
    expect(key, isNotNull);
    expect(fees[key], 0);
  });

  test('unsupported neighborhood never receives another neighborhood rate', () {
    expect(DeliveryFeeResolver.findNeighborhoodKey(fees, 'Centro'), isNull);
    expect(
      DeliveryFeeResolver.findNeighborhoodKey(fees, 'Saco Grande Norte'),
      isNull,
    );
  });

  test('missing profile neighborhood cannot silently select a rate', () {
    expect(DeliveryFeeResolver.findNeighborhoodKey(fees, ''), isNull);
    expect(DeliveryFeeResolver.findNeighborhoodKey(fees, '   '), isNull);
  });

  test(
    'absence of neighborhood rates does not invent a neighborhood match',
    () {
      expect(
        DeliveryFeeResolver.findNeighborhoodKey({}, 'Monte Verde'),
        isNull,
      );
    },
  );
}
