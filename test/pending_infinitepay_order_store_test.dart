import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mane_delivery/services/pending_infinitepay_order_store.dart';

void main() {
  late PendingInfinitePayOrderStore store;
  var generated = 0;
  final now = DateTime.utc(2026, 11, 7);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = PendingInfinitePayOrderStore(await SharedPreferences.getInstance());
    generated = 0;
  });
  Future<PendingInfinitePayIdentity> reserve({
    String user = 'cliente',
    String cart = 'carrinho',
    Future<PendingInfinitePayState> Function(String)? state,
  }) => store.reserve(
    uid: user,
    restaurantId: 'pizza-floripa',
    cartSignature: cart,
    createOrderId: () => 'pedido_${++generated}',
    now: now,
    checkServer: state ?? (_) async => PendingInfinitePayState.pending,
  );

  test('reload e retomada reutilizam o mesmo pedido pendente', () async {
    final first = await reserve();
    final second = await reserve();
    expect(second.orderId, first.orderId);
    expect(generated, 1);
  });
  test(
    'escrita anterior incerta retoma o mesmo ID se documento ainda não existe',
    () async {
      final first = await reserve();
      final second = await reserve(
        state: (_) async => PendingInfinitePayState.missing,
      );
      expect(second.orderId, first.orderId);
      expect(generated, 1);
    },
  );
  test('falha na consulta ao servidor não cria outra cobrança', () async {
    await reserve();
    await expectLater(
      reserve(state: (_) async => throw StateError('offline')),
      throwsStateError,
    );
    expect(generated, 1);
  });
  test(
    'pedido concluído permite nova compra; usuário e carrinho são separados',
    () async {
      await reserve();
      final completed = await reserve(
        state: (_) async => PendingInfinitePayState.completed,
      );
      expect(completed.orderId, 'pedido_2');
      expect((await reserve(user: 'outro')).orderId, 'pedido_3');
      expect((await reserve(cart: 'novo-carrinho')).orderId, 'pedido_4');
    },
  );
  test(
    'simulação Mercado Pago não compartilha tentativa com pagamento antigo',
    () async {
      final old = await reserve();
      final simulation = await store.reserve(
        uid: 'cliente',
        restaurantId: 'pizza-floripa',
        cartSignature: 'carrinho',
        namespace: 'mercadopago_test',
        createOrderId: () => 'mp_teste',
        now: now,
        checkServer: (_) async => PendingInfinitePayState.pending,
      );
      expect(simulation.orderId, 'mp_teste');
      expect((await reserve()).orderId, old.orderId);
    },
  );
}
