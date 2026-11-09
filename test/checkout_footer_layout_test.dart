import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/widgets/checkout/checkout_footer_layout.dart';

void main() {
  compactFooterTests();
  for (final viewport in const [Size(1036, 558), Size(360, 640)]) {
    testWidgets(
      'checkout leaves room for content and a floating notice at $viewport',
      (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final messenger = GlobalKey<ScaffoldMessengerState>();
        const footerKey = Key('checkout-footer');
        const actionsKey = Key('checkout-actions');
        const bodyKey = Key('checkout-body');
        await tester.pumpWidget(
          MaterialApp(
            scaffoldMessengerKey: messenger,
            home: Scaffold(
              appBar: AppBar(title: const Text('Finalizar pedido')),
              body: Container(key: bodyKey),
              bottomNavigationBar: SafeArea(
                key: footerKey,
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 11, 16, 14),
                  child: CheckoutFooterLayout(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: const SizedBox(
                        key: actionsKey,
                        width: double.infinity,
                        height: 137,
                        child: Text('Total e ações do pedido'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final footer = tester.getRect(find.byKey(footerKey));
        final actions = tester.getRect(find.byKey(actionsKey));
        final body = tester.getRect(find.byKey(bodyKey));
        expect(footer.height, actions.height + 25);
        expect(body.height, greaterThan(300));
        expect(footer.bottom, viewport.height);
        expect(actions.width, lessThanOrEqualTo(760));

        // A notice from the previous route can still be floating on arrival.
        messenger.currentState!.showSnackBar(
          const SnackBar(
            content: Text('Verifique o pagamento deste pedido.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 5),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(tester.takeException(), isNull);
        final notice = tester.getRect(find.byType(SnackBar));
        expect(notice.top, greaterThanOrEqualTo(0));
        expect(notice.bottom, lessThanOrEqualTo(footer.top));
        expect(
          find.text('Verifique o pagamento deste pedido.'),
          findsOneWidget,
        );
      },
    );
  }
}

// Production footer: exercise the actual total/action layout at small sizes.
void compactFooterTests() {
  for (final viewport in const [
    Size(360, 640),
    Size(320, 568),
    Size(1036, 558),
  ]) {
    testWidgets(
      'compact payment footer keeps the summary visible at $viewport',
      (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var resumed = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(title: const Text('Finalizar pedido')),
              body: const SizedBox.expand(key: Key('visible-summary')),
              bottomNavigationBar: CheckoutSummaryFooter(
                total: 'R\$ 67,00',
                actionLabel: 'Retomar pagamento',
                actionIcon: Icons.payment_rounded,
                onContinue: () => resumed = true,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byKey(const Key('visible-summary'))).height,
          greaterThan(300),
        );
        expect(
          tester.getSize(find.byType(CheckoutSummaryFooter)).height,
          lessThan(150),
        );
        await tester.tap(find.text('Retomar pagamento'));
        expect(resumed, true);
      },
    );
  }
  testWidgets('large text keeps the entire checkout action readable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: CheckoutSummaryFooter(
            total: 'R\$ 1.234,56',
            actionLabel: 'Informar dados do cliente',
            actionIcon: Icons.person_outline,
            onContinue: () {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Informar dados do cliente'), findsOneWidget);
    expect(
      tester.getSize(find.byType(CheckoutSummaryFooter)).height,
      lessThan(260),
    );
  });
}
