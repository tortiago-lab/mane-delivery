import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/customer_profile_validation.dart';

void main() {
  test('legacy profiles without email must be completed before checkout', () {
    for (final value in <String?>[null, '', '   ']) {
      expect(validateCustomerEmail(value), 'Informe seu e-mail.');
    }
  });
  test('invalid or oversized email cannot complete the profile', () {
    for (final value in [
      'cliente',
      'cliente@',
      'a b@example.com',
      'a@example',
      '${'a' * 250}@example.com',
    ]) {
      expect(validateCustomerEmail(value), isNotNull);
    }
  });
  test(
    'a saved valid email can be reused, including surrounding whitespace',
    () {
      expect(validateCustomerEmail(' cliente+pix@example.com '), isNull);
    },
  );
}
