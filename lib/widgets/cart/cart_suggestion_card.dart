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
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE6E8EB)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Sugestão para acompanhar',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF666B72),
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
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final add = OutlinedButton.icon(
              onPressed: onAdd,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF202124),
                side: const BorderSide(color: Color(0xFFD9DDE1)),
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(
                'Adicionar',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
                  Align(alignment: Alignment.centerRight, child: add),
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
