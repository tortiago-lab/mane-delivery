import 'package:flutter/material.dart';
import '../../models/product.dart';

/// An optional accompaniment. Only the explicit add callback opens selection.
class CartSuggestionCard extends StatelessWidget {
  const CartSuggestionCard({
    super.key,
    required this.product,
    required this.onAdd,
    required this.onDismiss,
  });

  final Produto product;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF8E1),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE4B534), width: 1.5),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFFFE9A6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.lightbulb_outline_rounded,
                color: Color(0xFF8A6100),
                size: 23,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Sugestão para seu pedido',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF634700),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Dispensar sugestão',
              onPressed: onDismiss,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: Color(0xFF74777C),
              ),
            ),
          ],
        ),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Opcional: este item ainda não está no carrinho.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: Color(0xFF6B571E),
            ),
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final add = FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFFC400),
                foregroundColor: const Color(0xFF29220B),
                elevation: 0,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(
                'Adicionar ao carrinho',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            );
            final details = Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: product.imagem.trim().isEmpty
                      ? _placeholder()
                      : Image.network(
                          product.imagem,
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _placeholder(),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF202124),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'R\$ ${product.preco.toStringAsFixed(2).replaceAll('.', ',')}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF202124),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!stacked) ...[const SizedBox(width: 12), add],
              ],
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                details,
                if (stacked) ...[
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: add),
                ],
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _placeholder() => Container(
    width: 56,
    height: 56,
    color: const Color(0xFFF5F6F7),
    child: const Icon(
      Icons.restaurant_outlined,
      size: 24,
      color: Color(0xFF92979C),
    ),
  );
}
