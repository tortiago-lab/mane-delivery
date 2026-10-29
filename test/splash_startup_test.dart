import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/screens/splash/splash_screen.dart';

void main() {
  testWidgets('cached splash opens the destination without Firebase probes', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));

    // Use the real declared assets, cached before testing the startup path.
    await tester.runAsync(() async {
      await Future.wait<void>([
        for (final path in [
          'assets/images/ponte_hercilio_luz_header.png',
          'assets/images/mane_mascote.png',
          'assets/images/mane_wordmark.png',
        ])
          precacheImage(AssetImage(path), context),
      ]);
    });

    // No Firebase app is initialized. Splash must not require a server probe.
    await tester.pumpWidget(
      MaterialApp(
        // Replace the warm-up app and its Navigator. Updating only `home`
        // can keep the previously generated root route alive.
        key: const ValueKey('splash-startup-app'),
        home: SplashScreen(
          nextRouteName: '/restaurante/teste',
          nextPage: Builder(
            builder: (context) => Scaffold(
              body: Text(ModalRoute.of(context)!.settings.name!),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(SplashScreen), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Start the destination immediately when cached artwork is ready, rather
    // than waiting through the previous 1350 ms minimum duration. Allow a
    // rendering frame; do not settle the animation before checking the bound.
    expect(find.text('/restaurante/teste'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
