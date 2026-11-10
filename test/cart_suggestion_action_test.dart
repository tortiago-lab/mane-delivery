import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/models/product.dart';
import 'package:mane_delivery/services/cart_suggestion_action.dart';
import 'package:mane_delivery/widgets/cart/cart_suggestion_card.dart';

const pizza = Produto(
  id: 1,
  nome: 'Quatro Queijos',
  descricao: '',
  preco: 60,
  imagem: '',
);
const drink = Produto(
  id: 2,
  nome: 'Coca-Cola 2L',
  descricao: '',
  preco: 15,
  imagem: '',
  adicionaisDisponiveis: [
    AdicionalProduto(id: 9, nome: 'Gelo extra', preco: 2),
  ],
);

class RouteCounter extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

void main() {
  test('one click adds one plain unit at the advertised base price', () {
    final original = ItemCarrinho(produto: pizza, quantidade: 1);
    final cart = {pizza.id: original};
    expect(
      addSuggestedProductToCart(
        cart: cart,
        product: drink,
        requiresOptions: false,
      ),
      isTrue,
    );
    expect(cart[drink.id]!.quantidade, 1);
    expect(cart[drink.id]!.valorTotal, 15);
    expect(cart[drink.id]!.adicionaisSelecionados, isEmpty);
    expect(cart[drink.id]!.observacao, isEmpty);
    expect(cart[pizza.id], same(original));
    expect(
      cart.values.fold<double>(0, (total, item) => total + item.valorTotal),
      75,
    );
  });
  test('repeated or stale clicks preserve quantity, extras and notes', () {
    const configured = ItemCarrinho(
      produto: drink,
      quantidade: 2,
      adicionaisSelecionados: [
        AdicionalProduto(id: 9, nome: 'Gelo extra', preco: 2),
      ],
      observacao: 'Entregar gelada',
    );
    final cart = {drink.id: configured};
    expect(
      addSuggestedProductToCart(
        cart: cart,
        product: drink,
        requiresOptions: false,
      ),
      isFalse,
    );
    expect(cart[drink.id], same(configured));
    expect(cart[drink.id]!.valorTotal, 34);
  });
  test('required choices cannot be skipped by quick add', () {
    final cart = <int, ItemCarrinho>{};
    expect(
      addSuggestedProductToCart(
        cart: cart,
        product: drink,
        requiresOptions: true,
      ),
      isFalse,
    );
    expect(cart, isEmpty);
  });
  test('invalid prices cannot create an item', () {
    for (final price in [0.0, -1.0, double.nan, double.infinity]) {
      final cart = <int, ItemCarrinho>{};
      expect(
        addSuggestedProductToCart(
          cart: cart,
          product: Produto(
            id: 3,
            nome: 'Inválido',
            descricao: '',
            preco: price,
            imagem: '',
          ),
          requiresOptions: false,
        ),
        isFalse,
      );
      expect(cart, isEmpty);
    }
  });
  testWidgets(
    'suggestion button updates items and totals without navigation or duplicate insertion',
    (tester) async {
      final cart = {
        pizza.id: const ItemCarrinho(produto: pizza, quantidade: 1),
      };
      final observer = RouteCounter();
      var dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => ListView(
                children: [
                  if (!dismissed)
                    CartSuggestionCard(
                      product: drink,
                      onDismiss: () => update(() => dismissed = true),
                      onAdd: () {
                        if (dismissed) return;
                        update(() {
                          if (addSuggestedProductToCart(
                            cart: cart,
                            product: drink,
                            requiresOptions: false,
                          )) {
                            dismissed = true;
                          }
                        });
                      },
                    ),
                  for (final item in cart.values)
                    Text('${item.quantidade}x ${item.produto.nome}'),
                  Text(
                    'Itens: ${cart.values.fold<int>(0, (count, item) => count + item.quantidade)}',
                  ),
                  Text(
                    'Subtotal: ${cart.values.fold<double>(0, (total, item) => total + item.valorTotal).toStringAsFixed(2)}',
                  ),
                  Text(
                    'Total com entrega: ${(7 + cart.values.fold<double>(0, (total, item) => total + item.valorTotal)).toStringAsFixed(2)}',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(cart.containsKey(drink.id), isFalse);
      final before = observer.pushes;
      await tester.tap(find.text('Adicionar ao carrinho'));
      await tester.tap(find.text('Adicionar ao carrinho'));
      await tester.pump();
      expect(find.byType(CartSuggestionCard), findsNothing);
      expect(find.text('1x Coca-Cola 2L'), findsOneWidget);
      expect(find.text('1x Quatro Queijos'), findsOneWidget);
      expect(find.text('Itens: 2'), findsOneWidget);
      expect(find.text('Subtotal: 75.00'), findsOneWidget);
      expect(find.text('Total com entrega: 82.00'), findsOneWidget);
      expect(observer.pushes, before);
      expect(cart[drink.id]!.quantidade, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
