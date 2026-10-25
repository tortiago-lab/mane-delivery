import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/widgets/order_received_card.dart';

void main() {
  testWidgets(
    'receipt identifies the saved order and makes WhatsApp optional',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: OrderReceivedCard(orderId: '#pedido123')),
        ),
      );

      expect(find.text('Pedido recebido!'), findsOneWidget);
      expect(find.text('Número do pedido: #pedido123'), findsOneWidget);
      expect(find.textContaining('Não é necessário enviar'), findsOneWidget);
      expect(find.textContaining('Acompanhe abaixo'), findsOneWidget);
      expect(find.textContaining('Você informou o pagamento'), findsNothing);
    },
  );

  testWidgets(
    'reporting Pix does not claim payment or acceptance is confirmed',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OrderReceivedCard(
              orderId: '#pix123',
              awaitingPixConfirmation: true,
            ),
          ),
        ),
      );

      expect(find.textContaining('Você informou o pagamento'), findsOneWidget);
      expect(find.textContaining('conferir o Pix e aceitar'), findsOneWidget);
    },
  );
}
