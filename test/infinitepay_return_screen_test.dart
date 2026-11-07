import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/screens/checkout/infinitepay_return_screen.dart';

void main() {
  test(
    'retorno leva apenas identificador, não confia em indicação de pagamento',
    () {
      expect(
        infinitePayReturnOrderId(
          '/pagamento-retorno?orderId=pedido_123&paid=true',
        ),
        'pedido_123',
      );
      expect(
        infinitePayReturnOrderId(
          '/pagamento-retorno?orderId=pedido_123&status=Pago',
        ),
        'pedido_123',
      );
    },
  );
  test('não aceita IDs ausentes, caminhos ou IDs ambíguos', () {
    for (final route in [
      '/pagamento-retorno',
      '/mane?orderId=123',
      '/pagamento-retorno?orderId=a&orderId=b',
      '/pagamento-retorno?orderId=..%2Foutro',
      '/pagamento-retorno?orderId=',
      '/pagamento-retorno?orderId=%23abc',
    ]) {
      expect(infinitePayReturnOrderId(route), isNull);
    }
  });
  test('somente o cliente dono vê o pedido InfinitePay retornado', () {
    final order = {'customerId': 'cliente', 'paymentMethod': 'InfinitePay'};
    expect(ownsInfinitePayReturnOrder(order, 'cliente'), isTrue);
    expect(ownsInfinitePayReturnOrder(order, 'outra-conta'), isFalse);
    expect(ownsInfinitePayReturnOrder(order, null), isFalse);
    expect(
      ownsInfinitePayReturnOrder({...order, 'paymentMethod': 'Pix'}, 'cliente'),
      isFalse,
    );
  });
}
