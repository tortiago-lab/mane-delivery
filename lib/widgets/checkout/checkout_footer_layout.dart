import 'package:flutter/material.dart';

/// Centers checkout actions while keeping the bottom bar at its content height.
class CheckoutFooterLayout extends StatelessWidget {
  final Widget child;

  const CheckoutFooterLayout({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Center(heightFactor: 1, child: child);
  }
}
