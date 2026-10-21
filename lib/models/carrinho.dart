import 'product.dart';

class Carrinho {
  static final List<Produto> itens = [];

  static void adicionar(Produto produto) {
    itens.add(produto);
  }

  static void remover(int index) {
    itens.removeAt(index);
  }

  static double total() {
    double valor = 0;

    for (var produto in itens) {
      valor += produto.preco;
    }

    return valor;
  }
}
