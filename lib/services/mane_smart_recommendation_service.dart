import '../models/product.dart';

// Deterministic suggestions from the restaurant's available catalog only.
String _normalize(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[áàâãä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[íìîï]'), 'i')
    .replaceAll(RegExp(r'[óòôõö]'), 'o')
    .replaceAll(RegExp(r'[úùûü]'), 'u')
    .replaceAll('ç', 'c');

Produto? maneSmartSuggestion({
  required List<Produto> availableCatalog,
  required List<ItemCarrinho> cart,
  bool enabled = true,
  bool dismissed = false,
  String mode = 'misto',
  Map<int, List<int>> manualLinks = const {},
  Map<int, int> productAliases = const {},
}) {
  if (!enabled || dismissed || cart.isEmpty) return null;
  final inCart = cart.map((item) => item.produto).toList();
  final cartIds = inCart.map((product) => product.id).toSet();
  final candidates = availableCatalog.where(
    (product) =>
        product.preco.isFinite &&
        product.preco > 0 &&
        !cartIds.contains(product.id),
  );
  if (mode != 'automatico') {
    for (final original in inCart) {
      for (final linkedId in manualLinks[original.id] ?? <int>[]) {
        final id = productAliases[linkedId] ?? linkedId;
        for (final candidate in candidates) {
          if (candidate.id == id) return candidate;
        }
      }
    }
  }
  if (mode == 'personalizado') return null;
  Produto? best;
  var bestScore = 0;
  for (final original in inCart) {
    for (final candidate in candidates) {
      final score = _score(original, candidate);
      if (score > bestScore) {
        best = candidate;
        bestScore = score;
      }
    }
  }
  return best;
}

int _score(Produto original, Produto candidate) {
  final source = _normalize('${original.nome} ${original.categoria}');
  final target = _normalize('${candidate.nome} ${candidate.categoria}');

  bool hasAny(String value, List<String> terms) => terms.any(
    (term) => term == 'gin'
        ? RegExp(r'(^|[^a-z])gin([^a-z]|$)').hasMatch(value)
        : value.contains(term),
  );

  const meals = <String>[
    'hamburg',
    'burger',
    'lanche',
    'sanduiche',
    'pizza',
    'pastel',
    'salgado',
    'cachorro quente',
    'hot dog',
    'marmita',
    'prato feito',
  ];
  const beverages = <String>[
    'refrigerante',
    'coca',
    'cola',
    'guarana',
    'sprite',
    'fanta',
    'pepsi',
    'suco',
    'agua',
    'bebidas',
    'bebida',
    'energetico',
  ];
  const alcoholic = <String>[
    'cerveja',
    'whisky',
    'vodka',
    'gin',
    'destilado',
    'drink',
  ];
  const sweets = <String>['acai', 'sorvete', 'sobremesa', 'doce', 'bolo'];

  if (hasAny(source, alcoholic)) {
    if (hasAny(target, ['gelo'])) return 100;
    if (hasAny(target, ['amendoim', 'petisco', 'salgadinho'])) return 75;
    if (hasAny(target, ['energetico', 'agua tonica'])) return 60;
  }
  if (hasAny(source, meals)) {
    if (hasAny(target, ['batata', 'fritas'])) return 100;
    if (hasAny(target, beverages) && !hasAny(target, alcoholic)) {
      return 90;
    }
    if (hasAny(target, ['sobremesa', 'doce'])) return 40;
  }
  if (hasAny(source, beverages)) {
    if (hasAny(target, ['salgadinho', 'petisco', 'amendoim'])) return 85;
    if (hasAny(target, ['gelo'])) return 70;
  }
  if (hasAny(source, sweets)) {
    if (hasAny(target, ['cafe', 'cappuccino'])) return 70;
    if (hasAny(source, ['acai']) &&
        hasAny(target, ['granola', 'leite em po', 'pacoca'])) {
      return 100;
    }
  }
  return 0;
}
