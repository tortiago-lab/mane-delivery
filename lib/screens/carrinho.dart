import 'package:flutter/material.dart';

import '../models/carrinho.dart';

class CarrinhoPage extends StatefulWidget {
  const CarrinhoPage({super.key});

  @override
  State<CarrinhoPage> createState() => _CarrinhoPageState();
}

class _CarrinhoPageState extends State<CarrinhoPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Meu Carrinho")),

      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              itemCount: Carrinho.itens.length,

              itemBuilder: (context, index) {
                final produto = Carrinho.itens[index];

                return Card(
                  child: ListTile(
                    title: Text(produto.nome),

                    subtitle: Text("R\$ ${produto.preco.toStringAsFixed(2)}"),

                    trailing: IconButton(
                      icon: const Icon(Icons.delete),

                      onPressed: () {
                        setState(() {
                          Carrinho.remover(index);
                        });
                      },
                    ),
                  ),
                );
              },
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),

            child: Column(
              children: [
                Text(
                  "Total: R\$ ${Carrinho.total().toStringAsFixed(2)}",

                  style: const TextStyle(
                    fontSize: 22,

                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 15),

                ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Pedido enviado!")),
                    );
                  },

                  child: const Text("Finalizar Pedido"),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
