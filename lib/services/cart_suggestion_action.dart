import '../models/product.dart';

/// Quick suggestions add one plain unit. Never overwrite an existing configured
/// item or bypass required choices; the screen keeps the customer in the cart.
bool addSuggestedProductToCart({
  required Map<int, ItemCarrinho> cart,
  required Produto product,
  required bool requiresOptions,
}) {
  if (requiresOptions ||
      cart.containsKey(product.id) ||
      !product.preco.isFinite ||
      product.preco <= 0) {
    return false;
  }
  cart[product.id] = ItemCarrinho(produto: product, quantidade: 1);
  return true;
}
