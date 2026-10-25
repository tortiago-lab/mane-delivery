import 'package:flutter/material.dart';

/// Receipt shown only after Firebase acknowledges the checkout write.
class OrderReceivedCard extends StatelessWidget {
  final String orderId;
  final bool awaitingPixConfirmation;

  const OrderReceivedCard({
    super.key,
    required this.orderId,
    this.awaitingPixConfirmation = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F6EC),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pedido recebido!',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text('Número do pedido: $orderId'),
          const SizedBox(height: 8),
          Text(
            awaitingPixConfirmation
                ? 'Você informou o pagamento. O restaurante ainda precisa '
                      'conferir o Pix e aceitar o pedido.'
                : 'Seu pedido foi salvo. Acompanhe abaixo a resposta do restaurante.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Não é necessário enviar uma mensagem no WhatsApp '
            'para concluir o pedido.',
          ),
        ],
      ),
    );
  }
}
