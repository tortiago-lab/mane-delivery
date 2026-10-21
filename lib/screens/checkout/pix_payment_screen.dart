import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models/product.dart';
import '../../services/firebase_order_service.dart';
import '../../services/pix_payload_service.dart';

class PixPaymentScreen extends StatefulWidget {
  final String orderId;
  final String restaurantId;
  final String restaurantName;
  final List<ItemCarrinho> items;
  final int itemCount;
  final double subtotal;
  final double deliveryFee;
  final double discount;
  final double total;
  final String deliveryAddress;
  final String deliveryDescription;
  final DateTime createdAt;

  const PixPaymentScreen({
    super.key,
    required this.orderId,
    required this.restaurantId,
    required this.restaurantName,
    required this.items,
    required this.itemCount,
    required this.subtotal,
    required this.deliveryFee,
    required this.discount,
    required this.total,
    required this.deliveryAddress,
    this.deliveryDescription = '',
    required this.createdAt,
  });

  @override
  State<PixPaymentScreen> createState() {
    return _PixPaymentScreenState();
  }
}

class _PixPaymentScreenState extends State<PixPaymentScreen> {
  static const Color _primaryColor = Color(0xFF1C1C1C);
  static const Color _accentColor = Color(0xFFFFC400);
  static const Color _backgroundColor = Color(0xFFF7F7F7);
  static const Color _successColor = Color(0xFF218C4A);
  static const Color _errorColor = Color(0xFFB42318);

  late Future<_PixPaymentData> _pixDataFuture;

  bool _reportingPayment = false;

  @override
  void initState() {
    super.initState();
    _pixDataFuture = _loadPixData();
  }

  String _formatPrice(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  String _createRestaurantId(String restaurantName) {
    var normalized = restaurantName.toLowerCase().trim();

    normalized = normalized
        .replaceAll(RegExp('[áàãâä]'), 'a')
        .replaceAll(RegExp('[éèêë]'), 'e')
        .replaceAll(RegExp('[íìîï]'), 'i')
        .replaceAll(RegExp('[óòõôö]'), 'o')
        .replaceAll(RegExp('[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    return normalized.isEmpty ? 'restaurante' : normalized;
  }

  Future<_PixPaymentData> _loadPixData() async {
    // Usa primeiro o ID real recebido pelo checkout. Isso evita transformar
    // "Mano's Beer" em "mano-s-beer", pois o ID correto é "manos-beer".
    final receivedRestaurantId = widget.restaurantId.trim();
    final restaurantId = receivedRestaurantId.isNotEmpty
        ? receivedRestaurantId
        : _createRestaurantId(widget.restaurantName);

    final firestore = FirebaseFirestore.instance;

    // Procura a configuração Pix em todas as coleções já utilizadas pelo
    // projeto, mantendo compatibilidade com restaurantes antigos e novos.
    final results = await Future.wait([
      firestore.collection('settings').doc(restaurantId).get(),
      firestore.collection('restaurant_settings').doc(restaurantId).get(),
      firestore.collection('restaurantes').doc(restaurantId).get(),
      firestore.collection('restaurants').doc(restaurantId).get(),
    ]);

    final dataSources = results
        .map((document) => document.data() ?? <String, dynamic>{})
        .toList();

    bool readBoolean(String field) {
      for (final data in dataSources) {
        if (data[field] == true) {
          return true;
        }
      }

      return false;
    }

    String readValue(String field) {
      for (final data in dataSources) {
        final value = data[field]?.toString().trim() ?? '';

        if (value.isNotEmpty) {
          return value;
        }
      }

      return '';
    }

    final acceptsPix = readBoolean('acceptsPix');

    if (!acceptsPix) {
      throw StateError('O restaurante ainda não ativou o pagamento via Pix.');
    }

    final pixKey = readValue('pixKey');
    final merchantName = readValue('pixMerchantName');
    final merchantCity = readValue('pixMerchantCity');

    if (pixKey.isEmpty || merchantName.isEmpty || merchantCity.isEmpty) {
      throw StateError('A configuração Pix do restaurante está incompleta.');
    }

    // O identificador da transação Pix deve conter somente letras e números.
    // O checkout cria pedidos como "#1234567890", então removemos o "#" e
    // limitamos o tamanho antes de gerar o payload.
    final rawTransactionId = widget.orderId.trim();
    var pixTransactionId = rawTransactionId.replaceAll(
      RegExp(r'[^A-Za-z0-9]'),
      '',
    );

    if (pixTransactionId.isEmpty) {
      pixTransactionId =
          'MANE${widget.createdAt.millisecondsSinceEpoch.toString()}';
    }

    if (pixTransactionId.length > 25) {
      pixTransactionId = pixTransactionId.substring(
        pixTransactionId.length - 25,
      );
    }

    final payload = PixPayloadService.generate(
      pixKey: pixKey,
      amount: widget.total,
      merchantName: merchantName.toUpperCase(),
      merchantCity: merchantCity.toUpperCase(),
      transactionId: pixTransactionId,
    );

    return _PixPaymentData(payload: payload, merchantName: merchantName);
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          backgroundColor: error ? _errorColor : _primaryColor,
          behavior: SnackBarBehavior.fixed,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  Future<void> _copyPixCode(String payload) async {
    await Clipboard.setData(ClipboardData(text: payload));

    if (!mounted) return;

    _showMessage('Código Pix copiado.');
  }

  Future<bool> _confirmPaymentReport() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          icon: Container(
            width: 66,
            height: 66,
            decoration: const BoxDecoration(
              color: Color(0xFFE7F6EC),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.pix_rounded,
              color: _successColor,
              size: 38,
            ),
          ),
          title: const Text(
            'Você já realizou o Pix?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _primaryColor,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: const Text(
            'Confirme somente depois de concluir o pagamento no aplicativo '
            'do seu banco. O restaurante verificará o recebimento.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF66757E),
              fontSize: 14,
              height: 1.4,
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(dialogContext, false);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primaryColor,
                      side: const BorderSide(color: Color(0xFFE3E8EB)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Ainda não',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(dialogContext, true);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: _successColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Sim, já paguei',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    return confirmed == true;
  }

  Future<void> _reportPayment() async {
    if (_reportingPayment) return;

    final confirmed = await _confirmPaymentReport();

    if (!confirmed || !mounted) {
      return;
    }

    setState(() {
      _reportingPayment = true;
    });

    try {
      // O pedido só é criado no Firebase neste momento.
      // A tela só fecha depois que o salvamento termina com sucesso.
      await FirebaseOrderService.createReportedPixOrder(
        orderId: widget.orderId,
        restaurantId: widget.restaurantId,
        restaurantName: widget.restaurantName,
        items: widget.items,
        itemCount: widget.itemCount,
        subtotal: widget.subtotal,
        deliveryFee: widget.deliveryFee,
        discount: widget.discount,
        total: widget.total,
        paymentMethod: 'Pix',
        deliveryAddress: widget.deliveryAddress,
        deliveryDescription: widget.deliveryDescription,
        createdAt: widget.createdAt,
      ).timeout(const Duration(seconds: 35));

      if (!mounted) return;

      Navigator.pop(context, true);
    } on TimeoutException catch (error, stackTrace) {
      debugPrint('Tempo esgotado ao enviar pedido Pix: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showMessage(
        'O envio demorou mais que o esperado. Verifique sua internet e tente '
        'novamente. Não faça outro Pix.',
        error: true,
      );
    } on FirebaseException catch (error, stackTrace) {
      debugPrint(
        'Erro do Firebase ao enviar pedido Pix: '
        '${error.code} - ${error.message}',
      );
      debugPrintStack(stackTrace: stackTrace);

      String message;

      switch (error.code) {
        case 'permission-denied':
          message =
              'O Firebase bloqueou o envio. Publique as regras corrigidas e '
              'tente novamente.';
          break;
        case 'unauthenticated':
          message = 'Não foi possível identificar o cliente. Tente novamente.';
          break;
        case 'network-request-failed':
        case 'unavailable':
          message = 'Sem conexão com o Firebase. Verifique sua internet.';
          break;
        default:
          message = 'Não foi possível enviar o pedido. Código: ${error.code}.';
      }

      _showMessage(message, error: true);
    } catch (error, stackTrace) {
      debugPrint('Erro ao enviar pedido Pix: $error');
      debugPrintStack(stackTrace: stackTrace);

      final message = error
          .toString()
          .replaceFirst('Bad state: ', '')
          .replaceFirst('Exception: ', '');

      _showMessage(
        message.isEmpty ? 'Não foi possível enviar o pedido.' : message,
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _reportingPayment = false;
        });
      }
    }
  }

  void _retry() {
    setState(() {
      _pixDataFuture = _loadPixData();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _primaryColor,
        elevation: 0,
        title: const Text(
          'Pagamento via Pix',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<_PixPaymentData>(
        future: _pixDataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: _accentColor),
            );
          }

          if (snapshot.hasError || snapshot.data == null) {
            final message =
                snapshot.error?.toString().replaceFirst('Bad state: ', '') ??
                'Não foi possível gerar o Pix.';

            return _buildError(message);
          }

          return _buildPaymentContent(snapshot.data!);
        },
      ),
    );
  }

  Widget _buildError(String message) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: _errorColor,
              size: 70,
            ),
            const SizedBox(height: 18),
            const Text(
              'Não foi possível gerar o Pix',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryColor,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF66757E),
                fontSize: 15,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _retry,
              style: FilledButton.styleFrom(
                backgroundColor: _primaryColor,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }


  Widget _buildPaymentSummary() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFE3E8EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.receipt_long_outlined,
                color: _accentColor,
                size: 22,
              ),
              SizedBox(width: 8),
              Text(
                'Resumo do pagamento',
                style: TextStyle(
                  color: _primaryColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          _buildPaymentSummaryRow(
            label: 'Subtotal',
            value: _formatPrice(widget.subtotal),
          ),
          const SizedBox(height: 10),
          _buildPaymentSummaryRow(
            label: 'Taxa de entrega',
            value: widget.deliveryFee == 0
                ? 'Grátis'
                : _formatPrice(widget.deliveryFee),
            valueColor: widget.deliveryFee == 0 ? _successColor : null,
          ),
          if (widget.discount > 0) ...[
            const SizedBox(height: 10),
            _buildPaymentSummaryRow(
              label: 'Desconto',
              value: '- ${_formatPrice(widget.discount)}',
              valueColor: _successColor,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          _buildPaymentSummaryRow(
            label: 'Total no Pix',
            value: _formatPrice(widget.total),
            highlighted: true,
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentSummaryRow({
    required String label,
    required String value,
    bool highlighted = false,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: highlighted
                  ? _primaryColor
                  : const Color(0xFF66757E),
              fontSize: highlighted ? 16 : 14,
              fontWeight: highlighted ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            color: valueColor ??
                (highlighted ? _accentColor : _primaryColor),
            fontSize: highlighted ? 18 : 14,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentContent(_PixPaymentData pixData) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(17, 18, 17, 35),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE3E8EB)),
            ),
            child: Column(
              children: [
                const Icon(Icons.pix_rounded, color: _successColor, size: 42),
                const SizedBox(height: 8),
                const Text(
                  'Escaneie para pagar',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _primaryColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Pedido ${widget.orderId}',
                  style: const TextStyle(
                    color: Color(0xFF718089),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE3E8EB)),
                  ),
                  child: QrImageView(
                    data: pixData.payload,
                    version: QrVersions.auto,
                    size: 230,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                  ),
                ),
                const SizedBox(height: 17),
                Text(
                  _formatPrice(widget.total),
                  style: const TextStyle(
                    color: _accentColor,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Recebedor: ${pixData.merchantName}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF66757E),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildPaymentSummary(),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(21),
              border: Border.all(color: const Color(0xFFE3E8EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pix Copia e Cola',
                  style: TextStyle(
                    color: _primaryColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _backgroundColor,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: SelectableText(
                    pixData.payload,
                    maxLines: 4,
                    style: const TextStyle(
                      color: Color(0xFF526168),
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 49,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      _copyPixCode(pixData.payload);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primaryColor,
                      side: const BorderSide(color: _primaryColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text(
                      'Copiar código Pix',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4DC),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: Color(0xFFB45309)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Conclua o Pix primeiro. Depois toque no botão abaixo '
                    'para enviar o pedido ao restaurante, que conferirá o '
                    'recebimento antes de preparar.',
                    style: TextStyle(
                      color: Color(0xFF7A5A16),
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: _reportingPayment ? null : _reportPayment,
              style: FilledButton.styleFrom(
                backgroundColor: _successColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _successColor.withValues(alpha: 0.55),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
              icon: _reportingPayment
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: Text(
                _reportingPayment
                    ? 'Informando pagamento...'
                    : 'Já realizei o pagamento',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: _reportingPayment
                ? null
                : () {
                    Navigator.maybePop(context);
                  },
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Voltar para revisar o pedido'),
            style: TextButton.styleFrom(foregroundColor: _primaryColor),
          ),
        ],
      ),
    );
  }
}

class _PixPaymentData {
  final String payload;
  final String merchantName;

  const _PixPaymentData({required this.payload, required this.merchantName});
}
