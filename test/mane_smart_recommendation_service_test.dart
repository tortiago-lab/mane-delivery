import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/models/product.dart';
import 'package:mane_delivery/services/mane_smart_recommendation_service.dart';

Produto product(int id, String name, String category, {double price = 10}) =>
    Produto(
      id: id,
      nome: name,
      categoria: category,
      descricao: '',
      preco: price,
      imagem: '',
    );

void main() {
  final pizza = product(1, 'Margherita', 'Pizza', price: 60);
  final cart = [ItemCarrinho(produto: pizza, quantidade: 1)];

  for (final name in [
    'Coca-Cola Original 2L',
    'Sprite 2L',
    'Guaraná Antarctica 2L',
    'Água Mineral sem Gás 500ml',
  ]) {
    test('pizza sugere $name pela categoria Bebidas', () {
      final drink = product(2, name, 'Bebidas');
      expect(
        maneSmartSuggestion(
          availableCatalog: [pizza, drink],
          cart: cart,
          mode: 'automatico',
        ),
        same(drink),
      );
      expect(
        cart.length,
        1,
      ); // Selecting an offer never mutates the buyer's cart.
    });
  }

  test(
    'não oferece outra pizza nem bebida alcoólica como complemento da pizza',
    () {
      expect(
        maneSmartSuggestion(
          availableCatalog: [
            pizza,
            product(2, 'Portuguesa', 'Pizza'),
            product(3, 'Cerveja', 'Bebidas'),
          ],
          cart: cart,
        ),
        isNull,
      );
    },
  );

  test('respeita função desligada, sugestão dispensada e carrinho vazio', () {
    final catalog = [pizza, product(2, 'Suco', 'Bebidas')];
    expect(
      maneSmartSuggestion(
        availableCatalog: catalog,
        cart: cart,
        enabled: false,
      ),
      isNull,
    );
    expect(
      maneSmartSuggestion(
        availableCatalog: catalog,
        cart: cart,
        dismissed: true,
      ),
      isNull,
    );
    expect(maneSmartSuggestion(availableCatalog: catalog, cart: []), isNull);
  });

  test(
    'modo personalizado usa a combinação do painel e converte ID do documento',
    () {
      final sweet = product(3, 'Pudim', 'Sobremesa');
      final drink = product(2, 'Sprite', 'Bebidas');
      expect(
        maneSmartSuggestion(
          availableCatalog: [pizza, drink, sweet],
          cart: cart,
          mode: 'personalizado',
          manualLinks: {
            1: [300],
          },
          productAliases: {300: 3},
        ),
        same(sweet),
      );
      expect(
        maneSmartSuggestion(
          availableCatalog: [pizza, drink],
          cart: cart,
          mode: 'personalizado',
        ),
        isNull,
      );
    },
  );

  test(
    'misto prioriza manual e usa automático se o produto escolhido estiver indisponível',
    () {
      final drink = product(2, 'Sprite', 'Bebidas');
      final sweet = product(3, 'Pudim', 'Sobremesa');
      final links = {
        1: [3],
      };
      expect(
        maneSmartSuggestion(
          availableCatalog: [pizza, drink, sweet],
          cart: cart,
          manualLinks: links,
        ),
        same(sweet),
      );
      expect(
        maneSmartSuggestion(
          availableCatalog: [pizza, drink],
          cart: cart,
          manualLinks: links,
        ),
        same(drink),
      );
    },
  );

  test('automático ignora combinação manual', () {
    final drink = product(2, 'Sprite', 'Bebidas');
    expect(
      maneSmartSuggestion(
        availableCatalog: [pizza, drink, product(3, 'Pudim', 'Sobremesa')],
        cart: cart,
        mode: 'automatico',
        manualLinks: {
          1: [3],
        },
      ),
      same(drink),
    );
  });

  test('não repete produtos do carrinho nem oferece preços inválidos', () {
    final drink = product(2, 'Sprite', 'Bebidas');
    expect(
      maneSmartSuggestion(
        availableCatalog: [pizza, drink],
        cart: [
          ...cart,
          ItemCarrinho(produto: drink, quantidade: 1),
        ],
      ),
      isNull,
    );
    for (final price in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
        maneSmartSuggestion(
          availableCatalog: [
            pizza,
            product(2, 'Sprite', 'Bebidas', price: price),
          ],
          cart: cart,
        ),
        isNull,
      );
    }
  });
}
