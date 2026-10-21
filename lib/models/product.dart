class AdicionalProduto {
  final int id;
  final String nome;
  final double preco;

  const AdicionalProduto({
    required this.id,
    required this.nome,
    required this.preco,
  });
}

class Produto {
  final int id;
  final String nome;
  final String descricao;
  final double preco;
  final String imagem;
  final String categoria;
  final List<AdicionalProduto> adicionaisDisponiveis;

  const Produto({
    this.id = 0,
    required this.nome,
    required this.descricao,
    required this.preco,
    required this.imagem,
    this.categoria = 'Outros',
    this.adicionaisDisponiveis = const [],
  });
}

class ItemCarrinho {
  final Produto produto;
  final int quantidade;
  final List<AdicionalProduto> adicionaisSelecionados;
  final String observacao;

  const ItemCarrinho({
    required this.produto,
    required this.quantidade,
    this.adicionaisSelecionados = const [],
    this.observacao = '',
  });

  double get valorAdicionais {
    return adicionaisSelecionados.fold(
      0,
      (total, adicional) => total + adicional.preco,
    );
  }

  double get valorUnitario {
    return produto.preco + valorAdicionais;
  }

  double get valorTotal {
    return valorUnitario * quantidade;
  }

  ItemCarrinho copyWith({
    Produto? produto,
    int? quantidade,
    List<AdicionalProduto>? adicionaisSelecionados,
    String? observacao,
  }) {
    return ItemCarrinho(
      produto: produto ?? this.produto,
      quantidade: quantidade ?? this.quantidade,
      adicionaisSelecionados:
          adicionaisSelecionados ?? this.adicionaisSelecionados,
      observacao: observacao ?? this.observacao,
    );
  }
}
