import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class MercadoPagoForm extends StatefulWidget {
  const MercadoPagoForm({
    super.key,
    required this.orderId,
    required this.workerUrl,
    this.mode = 'test',
    this.initialPaymentMethod = 'all',
  });
  final String orderId;
  final String workerUrl;
  final String mode;
  final String initialPaymentMethod;
  @override
  State<MercadoPagoForm> createState() => _MercadoPagoFormState();
}

class _MercadoPagoFormState extends State<MercadoPagoForm> {
  web.HTMLIFrameElement? _frame;
  late final JSFunction _listener;
  String? _error;
  @override
  void initState() {
    super.initState();
    _listener = ((web.Event event) {
      final message = event as web.MessageEvent;
      if (message.origin != web.window.location.origin ||
          message.source != _frame?.contentWindow) {
        return;
      }
      final raw = message.data.dartify();
      if (raw is! String) return;
      try {
        final data = jsonDecode(raw);
        if (data is Map && data['type'] == 'mane:mercadopago:ready') {
          _authorize();
        }
      } catch (_) {
        /* Ignore messages from unrelated frames. */
      }
    }).toJS;
    web.window.addEventListener('message', _listener);
  }

  Future<void> _authorize() async {
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken(true);
      if (!mounted) return;
      if (token == null) throw StateError('missing_session');
      _frame?.contentWindow?.postMessage(
        jsonEncode({
          'type': 'mane:mercadopago:init',
          'orderId': widget.orderId,
          'workerUrl': widget.workerUrl,
          'token': token,
          'mode': widget.mode,
          'initialPaymentMethod': widget.initialPaymentMethod,
        }).toJS,
        web.window.location.origin.toJS,
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Não foi possível validar sua sessão. Volte e abra o teste novamente.',
        );
      }
    }
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(padding: const EdgeInsets.all(20), child: Text(_error!)),
      );
    }
    return HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as web.HTMLIFrameElement;
        _frame = frame;
        frame.title = widget.mode == 'production'
            ? 'Pagamento seguro'
            : 'Pagamento de teste Mercado Pago';
        frame.style.border = '0';
        frame.style.width = '100%';
        frame.style.height = '100%';
        frame.setAttribute('allow', 'payment');
        frame.src = Uri.base.resolve('/mercadopago-checkout.html').toString();
      },
    );
  }
}
