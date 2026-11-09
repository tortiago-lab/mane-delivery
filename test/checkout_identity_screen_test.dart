import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/screens/auth/checkout_identity_screen.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<void> Function() signIn,
    ValueChanged<bool?> onResult,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              onResult(
                await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CheckoutIdentityScreen(signInWithGoogle: signIn),
                  ),
                ),
              );
            },
            child: const Text('Continuar pedido'),
          ),
        ),
      ),
    );
    expect(find.text('Continuar com Google'), findsNothing);
    await tester.tap(find.text('Continuar pedido'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'identification appears after continuing the cart, then advances on Google success',
    (tester) async {
      bool? result;
      await open(tester, () async {}, (value) => result = value);
      await tester.tap(find.text('Continuar com Google'));
      await tester.pumpAndSettle();
      expect(result, true);
    },
  );
  testWidgets('manual checkout remains available without a Google login', (
    tester,
  ) async {
    bool? result;
    var calls = 0;
    await open(tester, () async {
      calls++;
    }, (value) => result = value);
    await tester.tap(find.text('Continuar com meus dados'));
    await tester.pumpAndSettle();
    expect(result, true);
    expect(calls, 0);
  });
  testWidgets('cancelling returns without advancing or dropping the cart', (
    tester,
  ) async {
    bool? result;
    await open(tester, () async {}, (value) => result = value);
    Navigator.of(tester.element(find.byType(CheckoutIdentityScreen))).pop();
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
  testWidgets(
    'Google errors keep the screen available and allow manual continuation',
    (tester) async {
      bool? result;
      await open(tester, () async {
        throw FirebaseAuthException(code: 'unauthorized-domain');
      }, (value) => result = value);
      await tester.tap(find.text('Continuar com Google'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Não foi possível entrar com Google.'),
        findsOneWidget,
      );
      expect(result, isNull);
      await tester.tap(find.text('Continuar com meus dados'));
      await tester.pumpAndSettle();
      expect(result, true);
    },
  );
  testWidgets('double taps do not launch two sign-in attempts', (tester) async {
    final pending = Completer<void>();
    var calls = 0;
    await open(tester, () {
      calls++;
      return pending.future;
    }, (_) {});
    await tester.tap(find.text('Continuar com Google'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
    expect(calls, 1);
    pending.complete();
    await tester.pumpAndSettle();
  });
}
