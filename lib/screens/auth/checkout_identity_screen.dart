import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../services/checkout_google_sign_in.dart';

class CheckoutIdentityScreen extends StatefulWidget {
  const CheckoutIdentityScreen({super.key, this.signInWithGoogle});
  final Future<void> Function()? signInWithGoogle;

  @override
  State<CheckoutIdentityScreen> createState() => _CheckoutIdentityScreenState();
}

class _CheckoutIdentityScreenState extends State<CheckoutIdentityScreen> {
  CheckoutGoogleSignIn? _google;
  bool _busy = false;
  String? _error;

  Future<void> _continueWithGoogle() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.signInWithGoogle != null) {
        await widget.signInWithGoogle!();
      } else {
        _google ??= CheckoutGoogleSignIn();
        await _google!.signIn();
      }
      if (mounted) Navigator.pop(context, true);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.code) {
          'popup-closed-by-user' || 'cancelled-popup-request' => null,
          'popup-blocked' =>
            'Permita a janela do Google ou continue com seus dados.',
          'unauthorized-domain' =>
            'O Google ainda não está autorizado neste endereço do Mané. Código: unauthorized-domain.',
          'operation-not-allowed' || 'admin-restricted-operation' =>
            'A entrada com Google precisa ser liberada nas configurações do aplicativo. Código: ${error.code}.',
          'account-exists-with-different-credential' =>
            'Este e-mail já tem outro método de acesso cadastrado. Código: account-exists-with-different-credential.',
          'network-request-failed' =>
            'Não foi possível conectar ao Google. Confira sua conexão e tente novamente.',
          'existing-account-retry' =>
            'Sua conta já existe. Toque novamente em Continuar com Google.',
          _ =>
            'Não foi possível entrar com Google. Tente novamente ou continue com seus dados. Código: ${error.code}.',
        };
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível entrar. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      appBar: AppBar(title: const Text('Identificação')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  const Icon(
                    Icons.shopping_bag_outlined,
                    size: 48,
                    color: Color(0xFFB58A00),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Complete seu cadastro',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Use sua conta Google ou preencha seus dados para continuar a compra.',
                    textAlign: TextAlign.center,
                    style: TextStyle(height: 1.6, color: Color(0xFF62666B)),
                  ),
                  const SizedBox(height: 28),
                  OutlinedButton(
                    onPressed: _busy ? null : _continueWithGoogle,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF202124),
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Continuar com Google',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.pop(context, true),
                    child: const Text('Continuar com meus dados'),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFB3261E)),
                        semanticsLabel: _error,
                      ),
                    ),
                  const SizedBox(height: 24),
                  const Text(
                    'Seus produtos continuam no carrinho.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Color(0xFF74777C)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
