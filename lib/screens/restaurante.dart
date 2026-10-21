import 'package:flutter/material.dart';

import '../services/dados.dart';
import '../models/carrinho.dart';
import 'carrinho.dart';

class RestaurantePage extends StatefulWidget {
  final String nome;

  const RestaurantePage({super.key, required this.nome});

  @override
  State<RestaurantePage> createState() => _RestaurantePageState();
}

class _RestaurantePageState extends State<RestaurantePage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.nome),

        actions: [
          IconButton(
            icon: const Icon(Icons.shopping_cart),

            onPressed: () {
              Navigator.push(
                context,

                MaterialPageRoute(builder: (context) => const CarrinhoPage()),
              );
            },
          ),
        ],
      ),

      body: ListView.builder(
        padding: const EdgeInsets.all(16),

        itemCount: Dados.produtos.length,

        itemBuilder: (context, index) {
          final produto = Dados.produtos[index];

          return Card(
            child: ListTile(
              title: Text(
                produto.nome,

                style: const TextStyle(fontWeight: FontWeight.bold),
              ),

              subtitle: Text(
                "${produto.descricao}\nR\$ ${produto.preco.toStringAsFixed(2)}",
              ),

              trailing: ElevatedButton(
                onPressed: () {
                  Carrinho.adicionar(produto);

                  setState(() {});
                },

                child: const Text("Adicionar"),
              ),
            ),
          );
        },
      ),
    );
  }
}
