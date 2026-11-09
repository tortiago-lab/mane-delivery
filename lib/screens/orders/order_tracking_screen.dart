import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../widgets/order_received_card.dart';

import '../../services/firebase_order_service.dart';
import '../../services/infinitepay_checkout_service.dart';
import '../checkout/mercadopago_test_screen.dart';
import 'order_chat_screen.dart';

class OrderTrackingScreen extends StatelessWidget {
  final String orderId;
  final String restaurantName;
  final double total;
  final String paymentMethod;
  final String deliveryAddress;
  final String initialStatus;
  final String restaurantId;
  final String? restaurantWhatsapp;
  final String? whatsappMessage;
  final bool showReceipt;

  final Future<String?> Function()? onAdvanceStatus;

  const OrderTrackingScreen({
    super.key,
    required this.orderId,
    required this.restaurantName,
    required this.total,
    required this.paymentMethod,
    required this.deliveryAddress,
    required this.initialStatus,
    this.onAdvanceStatus,
    this.restaurantId = '',
    this.restaurantWhatsapp,
    this.whatsappMessage,
    this.showReceipt = false,
  });

  // Identidade visual oficial do Mané Delivery.
  static const Color primaryColor = Color(0xFF1C1C1C);
  static const Color primaryDarkColor = Color(0xFF1C1C1C);
  static const Color accentColor = Color(0xFFFFC400);
  static const Color accentDarkColor = Color(0xFF8A6500);
  static const Color backgroundColor = Color(0xFFFFFFFF);
  static const Color successColor = Color(0xFF218C4A);
  static const Color canceledColor = Color(0xFFB42318);
  static const Color waitingColor = accentDarkColor;

  static const List<_OrderStatus> _pixStatuses = [
    _OrderStatus(
      title: 'Aguardando pagamento',
      description: 'Faça o Pix usando o QR Code ou o código Copia e Cola.',
      icon: Icons.pix_rounded,
    ),
    _OrderStatus(
      title: 'Aguardando confirmação do Pix',
      description: 'O restaurante está conferindo o recebimento do Pix.',
      icon: Icons.manage_search_rounded,
    ),
    _OrderStatus(
      title: 'Pedido confirmado',
      description: 'O restaurante confirmou o pagamento e aceitou o pedido.',
      icon: Icons.receipt_long_rounded,
    ),
    _OrderStatus(
      title: 'Preparando seu pedido',
      description: 'O restaurante está preparando os produtos.',
      icon: Icons.restaurant_rounded,
    ),
    _OrderStatus(
      title: 'Saiu para entrega',
      description: 'O entregador está indo até o seu endereço.',
      icon: Icons.delivery_dining_rounded,
    ),
    _OrderStatus(
      title: 'Pedido entregue',
      description: 'Seu pedido chegou ao destino.',
      icon: Icons.check_circle_rounded,
    ),
  ];

  static const List<_OrderStatus> _standardStatuses = [
    _OrderStatus(
      title: 'Aguardando confirmação',
      description: 'O restaurante está analisando o seu pedido.',
      icon: Icons.hourglass_top_rounded,
    ),
    _OrderStatus(
      title: 'Pedido confirmado',
      description: 'O restaurante aceitou o seu pedido.',
      icon: Icons.receipt_long_rounded,
    ),
    _OrderStatus(
      title: 'Preparando seu pedido',
      description: 'O restaurante está preparando os produtos.',
      icon: Icons.restaurant_rounded,
    ),
    _OrderStatus(
      title: 'Saiu para entrega',
      description: 'O entregador está indo até o seu endereço.',
      icon: Icons.delivery_dining_rounded,
    ),
    _OrderStatus(
      title: 'Pedido entregue',
      description: 'Seu pedido chegou ao destino.',
      icon: Icons.check_circle_rounded,
    ),
  ];

  static const List<_OrderStatus> _infinitePayStatuses = [
    _OrderStatus(
      title: 'Aguardando pagamento',
      description: 'Conclua o pagamento no checkout seguro da InfinitePay.',
      icon: Icons.payment_rounded,
    ),
    _OrderStatus(
      title: 'Pagamento confirmado',
      description: 'A InfinitePay confirmou o pagamento deste pedido.',
      icon: Icons.verified_rounded,
    ),
    _OrderStatus(
      title: 'Preparando seu pedido',
      description: 'O restaurante está preparando os produtos.',
      icon: Icons.restaurant_rounded,
    ),
    _OrderStatus(
      title: 'Saiu para entrega',
      description: 'O entregador está indo até o seu endereço.',
      icon: Icons.delivery_dining_rounded,
    ),
    _OrderStatus(
      title: 'Pedido entregue',
      description: 'Seu pedido chegou ao destino.',
      icon: Icons.check_circle_rounded,
    ),
  ];

  String get _orderDocumentId {
    return orderId.trim().replaceAll('#', '');
  }

  bool get _isPix {
    return paymentMethod.trim().toLowerCase() == 'pix';
  }

  bool get _isInfinitePay {
    return paymentMethod.trim().toLowerCase() == 'infinitepay';
  }

  bool get _isMercadoPago =>
      paymentMethod.trim().toLowerCase() == 'mercado pago';
  bool get _sixSteps => _isPix || _isMercadoPago;

  List<_OrderStatus> get _statuses {
    if (_isMercadoPago) {
      return [
        const _OrderStatus(
          title: 'Aguardando pagamento',
          description: 'Pague com Pix ou cartão. A confirmação é automática.',
          icon: Icons.payment_rounded,
        ),
        ..._standardStatuses,
      ];
    }
    if (_isPix) return _pixStatuses;
    return _isInfinitePay ? _infinitePayStatuses : _standardStatuses;
  }

  int _statusIndex(String status) {
    final normalized = status.trim().toLowerCase();

    switch (normalized) {
      case 'aguardando pagamento':
        return 0;

      case 'aguardando confirmação do pix':
      case 'aguardando confirmacao do pix':
        return _sixSteps ? 1 : 0;

      case 'aguardando confirmação':
      case 'aguardando confirmacao':
      case 'aguardando':
      case 'pendente':
        return _sixSteps ? 1 : 0;

      case 'confirmado':
        return _sixSteps ? 2 : 1;

      case 'preparando':
      case 'em preparo':
        return _sixSteps ? 3 : 2;

      case 'saiu para entrega':
      case 'a caminho':
      case 'em rota':
        return _sixSteps ? 4 : 3;

      case 'entregue':
      case 'finalizado':
      case 'concluído':
      case 'concluido':
        return _sixSteps ? 5 : 4;

      default:
        return 0;
    }
  }

  bool _isCanceled(String status) {
    final normalized = status.trim().toLowerCase();

    return normalized == 'cancelado' ||
        normalized == 'cancelada' ||
        normalized == 'recusado' ||
        normalized == 'recusada';
  }

  String _formatPrice(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  String _estimatedTime(String status) {
    final normalized = status.trim().toLowerCase();

    switch (normalized) {
      case 'confirmado':
        return '35–45 min';

      case 'preparando':
      case 'em preparo':
        return '30–40 min';

      case 'saiu para entrega':
      case 'a caminho':
      case 'em rota':
        return '10–20 min';

      case 'entregue':
      case 'finalizado':
      case 'concluído':
      case 'concluido':
        return 'Entregue';

      default:
        return 'Aguardando o restaurante';
    }
  }

  String _mainMessage(String status, bool canceled) {
    if (canceled) {
      return 'Pedido recusado';
    }

    final normalized = status.trim().toLowerCase();

    switch (normalized) {
      case 'aguardando pagamento':
        if (_isMercadoPago) return 'Aguardando pagamento online';
        return _isInfinitePay
            ? 'Aguardando pagamento pela InfinitePay'
            : 'Aguardando seu pagamento Pix';

      case 'aguardando confirmação do pix':
      case 'aguardando confirmacao do pix':
        return 'Pagamento informado';

      case 'aguardando confirmação':
      case 'aguardando confirmacao':
        return 'Aguardando confirmação';

      case 'confirmado':
        return _isInfinitePay
            ? 'Pagamento confirmado pela InfinitePay'
            : 'Pedido aceito pelo restaurante';

      case 'preparando':
      case 'em preparo':
        return 'Seu pedido está sendo preparado';

      case 'saiu para entrega':
      case 'a caminho':
      case 'em rota':
        return 'O entregador está a caminho';

      case 'entregue':
      case 'finalizado':
      case 'concluído':
      case 'concluido':
        return 'Pedido entregue com sucesso';

      default:
        return 'Acompanhando pedido';
    }
  }

  Future<void> _contactRestaurant(
    BuildContext context,
    Map<String, dynamic>? orderData,
  ) async {
    try {
      var phone = restaurantWhatsapp ?? '';
      if (phone.trim().isEmpty) {
        final id = orderData?['restaurantId']?.toString() ?? restaurantId;
        if (id.isNotEmpty) {
          final document = await FirebaseFirestore.instance
              .collection('restaurantes')
              .doc(id)
              .get()
              .timeout(const Duration(seconds: 12));
          final data = document.data();
          for (final key in const [
            'whatsapp',
            'whatsappNumber',
            'phone',
            'phoneNumber',
            'telefone',
            'celular',
          ]) {
            final candidate = data?[key]?.toString() ?? '';
            if (candidate.replaceAll(RegExp(r'\D'), '').length >= 10) {
              phone = candidate;
              break;
            }
          }
        }
      }
      var digits = phone
          .replaceAll(RegExp(r'\D'), '')
          .replaceFirst(RegExp(r'^0+'), '');
      if (digits.length == 10 || digits.length == 11) {
        digits = '55$digits';
      }
      if (digits.length < 12 || digits.length > 13) {
        throw StateError('WhatsApp indisponível');
      }
      final uri = Uri.https('wa.me', '/$digits', {
        'text':
            whatsappMessage ??
            'Olá! Gostaria de falar sobre o pedido $orderId no $restaurantName.',
      });
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (!opened) throw StateError('Não foi possível abrir o WhatsApp');
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível abrir o WhatsApp. Seu pedido continua salvo. '
            'Você também pode usar o chat do pedido.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: primaryColor,
        elevation: 0,
        title: const Text(
          'Acompanhar pedido',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseOrderService.watchOrder(orderId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: accentColor),
            );
          }

          if (snapshot.hasError) {
            return _buildErrorMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Não foi possível acompanhar o pedido',
              message: 'Verifique a conexão e as regras do Firebase.',
            );
          }

          final document = snapshot.data;

          if (document == null || !document.exists) {
            return _buildErrorMessage(
              icon: Icons.receipt_long_outlined,
              title: 'Pedido não encontrado',
              message: 'Não encontramos este pedido no Firebase.',
            );
          }

          final data = document.data();

          final firebaseStatus = data?['status']?.toString() ?? initialStatus;

          final currentStatus = _statusIndex(firebaseStatus);

          final canceled = _isCanceled(firebaseStatus);

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(17, 18, 17, 35),
            child: Column(
              children: [
                if (showReceipt &&
                    !canceled &&
                    (!_isMercadoPago ||
                        (data?['paymentStatus'] == 'Pago' &&
                            data?['mercadoPagoReconciliationStatus'] !=
                                'review_required'))) ...[
                  OrderReceivedCard(
                    orderId: orderId,
                    awaitingPixConfirmation: _isPix && currentStatus == 1,
                  ),
                  const SizedBox(height: 18),
                ],
                if (_isMercadoPago &&
                    data?['mercadoPagoReconciliationStatus'] ==
                        'review_required') ...[
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'O pagamento precisa ser conferido pelo restaurante. Entre em contato pelo chat antes de pagar novamente.',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _buildStatusHeader(currentStatus, canceled, firebaseStatus),
                const SizedBox(height: 18),
                if (_isMercadoPago &&
                    !canceled &&
                    firebaseStatus.trim().toLowerCase() ==
                        'aguardando pagamento' &&
                    data?['mercadoPagoReconciliationStatus'] !=
                        'review_required') ...[
                  FilledButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            MercadoPagoPaymentScreen(orderId: _orderDocumentId),
                      ),
                    ),
                    icon: const Icon(Icons.payment_rounded),
                    label: const Text('Continuar pagamento'),
                  ),
                  const SizedBox(height: 18),
                ],
                if (_isInfinitePay &&
                    !canceled &&
                    firebaseStatus.trim().toLowerCase() ==
                        'aguardando pagamento' &&
                    data?['paymentStatus'] != 'Pago') ...[
                  InfinitePayResumePaymentCard(orderId: _orderDocumentId),
                  const SizedBox(height: 18),
                ],
                if (canceled)
                  _buildCanceledNotice()
                else
                  _buildTimeline(currentStatus),
                const SizedBox(height: 18),
                _buildChatCard(firebaseStatus),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _contactRestaurant(context, data),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Falar pelo WhatsApp (opcional)'),
                ),
                const SizedBox(height: 18),
                _buildOrderInformation(),
                const SizedBox(height: 18),
                _buildDeliveryAddress(),
                const SizedBox(height: 18),
                _buildAutomaticUpdateMessage(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatusHeader(
    int currentStatus,
    bool canceled,
    String firebaseStatus,
  ) {
    final normalizedStatus = firebaseStatus.trim().toLowerCase();

    final waiting =
        !canceled &&
        (normalizedStatus == 'aguardando pagamento' ||
            normalizedStatus == 'aguardando confirmação do pix' ||
            normalizedStatus == 'aguardando confirmacao do pix' ||
            normalizedStatus == 'aguardando confirmação' ||
            normalizedStatus == 'aguardando confirmacao');

    final delivered = !canceled && currentStatus == _statuses.length - 1;

    Color cardBackground;
    Color iconColor;
    Color titleColor;
    Color subtitleColor;
    IconData icon;

    if (canceled) {
      cardBackground = const Color(0xFFFFE9E7);
      iconColor = canceledColor;
      titleColor = canceledColor;
      subtitleColor = const Color(0xFF85504B);
      icon = Icons.cancel_rounded;
    } else if (waiting) {
      cardBackground = const Color(0xFFFFF4DC);
      iconColor = waitingColor;
      titleColor = primaryColor;
      subtitleColor = const Color(0xFF7A5A16);
      icon = normalizedStatus == 'aguardando pagamento'
          ? ((_isInfinitePay || _isMercadoPago)
                ? Icons.payment_rounded
                : Icons.pix_rounded)
          : Icons.hourglass_top_rounded;
    } else if (delivered) {
      cardBackground = const Color(0xFFE7F6EC);
      iconColor = successColor;
      titleColor = primaryColor;
      subtitleColor = const Color(0xFF53716A);
      icon = Icons.check_rounded;
    } else {
      cardBackground = primaryColor;
      iconColor = Colors.white;
      titleColor = Colors.white;
      subtitleColor = Colors.white.withValues(alpha: 0.78);
      icon = _statuses[currentStatus].icon;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cardBackground,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: canceled || waiting || delivered
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 41),
          ),
          const SizedBox(height: 15),
          Text(
            _mainMessage(firebaseStatus, canceled),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: titleColor,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _statusSubtitle(
              firebaseStatus: firebaseStatus,
              canceled: canceled,
              waiting: waiting,
              delivered: delivered,
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: subtitleColor, fontSize: 14, height: 1.35),
          ),
        ],
      ),
    );
  }

  String _statusSubtitle({
    required String firebaseStatus,
    required bool canceled,
    required bool waiting,
    required bool delivered,
  }) {
    if (canceled) {
      return 'O restaurante não aceitou este pedido.';
    }

    if (waiting) {
      final normalizedStatus = firebaseStatus.trim().toLowerCase();

      if (normalizedStatus == 'aguardando pagamento') {
        if (_isMercadoPago) {
          return 'A confirmação é automática. Se você já pagou, acompanhe a atualização sem fazer outro pagamento.';
        }
        if (_isInfinitePay) {
          return 'A confirmação é automática após a InfinitePay verificar '
              'o pagamento. Se você já pagou, aguarde a atualização.';
        }
        return 'Finalize o Pix e toque em '
            '“Já realizei o pagamento”.';
      }

      if (normalizedStatus == 'aguardando confirmação do pix' ||
          normalizedStatus == 'aguardando confirmacao do pix') {
        return 'O restaurante vai conferir o '
            'recebimento antes de preparar.';
      }

      return 'O restaurante recebeu o pedido '
          'e precisa confirmar.';
    }

    if (delivered) {
      return 'Obrigado por pedir pelo '
          'Mané Delivery!';
    }

    return 'Previsão de entrega: '
        '${_estimatedTime(firebaseStatus)}';
  }

  Widget _buildTimeline(int currentStatus) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5E9EC)),
      ),
      child: Column(
        children: List.generate(_statuses.length, (index) {
          final status = _statuses[index];
          final completed = index <= currentStatus;
          final current = index == currentStatus;
          final isLast = index == _statuses.length - 1;

          final circleColor = currentStatus == 0 && index == 0
              ? waitingColor
              : accentColor;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 48,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: completed
                            ? circleColor
                            : const Color(0xFFE9EDF0),
                        shape: BoxShape.circle,
                        border: current
                            ? Border.all(
                                color: circleColor.withValues(alpha: 0.30),
                                width: 5,
                              )
                            : null,
                      ),
                      child: Icon(
                        status.icon,
                        color: completed
                            ? circleColor == accentColor
                                  ? primaryDarkColor
                                  : Colors.white
                            : const Color(0xFF9DA8AE),
                        size: 21,
                      ),
                    ),
                    if (!isLast)
                      Container(
                        width: 3,
                        height: 50,
                        color: index < currentStatus
                            ? accentColor
                            : const Color(0xFFE1E6E9),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.title,
                        style: TextStyle(
                          color: completed
                              ? primaryColor
                              : const Color(0xFF929EA5),
                          fontSize: 15,
                          fontWeight: current
                              ? FontWeight.w900
                              : FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        status.description,
                        style: TextStyle(
                          color: completed
                              ? const Color(0xFF687880)
                              : const Color(0xFFA2ACB2),
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildCanceledNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFFFC9C4)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: canceledColor),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Este pedido não será preparado nem '
              'enviado. Você pode voltar ao cardápio '
              'e realizar outro pedido.',
              style: TextStyle(color: Color(0xFF79504C), height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatCard(String status) {
    final chatClosed =
        _isCanceled(status) ||
        status.trim().toLowerCase() == 'entregue' ||
        status.trim().toLowerCase() == 'finalizado' ||
        status.trim().toLowerCase() == 'concluído' ||
        status.trim().toLowerCase() == 'concluido';

    final messagesStream = FirebaseFirestore.instance
        .collection('pedidos')
        .doc(_orderDocumentId)
        .collection('mensagens')
        .snapshots();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFD7E5E6)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.chat_bubble_outline_rounded,
              color: primaryColor,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Precisa falar com o restaurante?',
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Converse diretamente sobre este pedido.',
                  style: TextStyle(color: Color(0xFF718087), fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: messagesStream,
            builder: (context, snapshot) {
              final unreadCount =
                  snapshot.data?.docs.where((document) {
                    final data = document.data();

                    return data['senderType'] == 'restaurant' &&
                        data['readByCustomer'] != true;
                  }).length ??
                  0;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) {
                            return OrderChatScreen(
                              orderId: _orderDocumentId,
                              restaurantName: restaurantName,
                            );
                          },
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(chatClosed ? 'Ver chat' : 'Conversar'),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: -7,
                      top: -8,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 22,
                          minHeight: 22,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE5483F),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          unreadCount > 9 ? '9+' : '$unreadCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOrderInformation() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFE5E9EC)),
      ),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined, color: accentDarkColor),
              SizedBox(width: 10),
              Text(
                'Detalhes do pedido',
                style: TextStyle(
                  color: primaryColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1),
          ),
          _buildInformationRow(label: 'Número', value: orderId),
          const SizedBox(height: 12),
          _buildInformationRow(label: 'Restaurante', value: restaurantName),
          const SizedBox(height: 12),
          _buildInformationRow(
            label: 'Pagamento',
            value: _isMercadoPago ? 'Pagamento online' : paymentMethod,
          ),
          const SizedBox(height: 12),
          _buildInformationRow(
            label: 'Total',
            value: _formatPrice(total),
            highlighted: true,
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryAddress() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFE5E9EC)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.location_on_outlined,
              color: accentDarkColor,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Endereço de entrega',
                  style: TextStyle(
                    color: primaryColor,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  deliveryAddress,
                  style: const TextStyle(color: Color(0xFF687880), height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAutomaticUpdateMessage() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4F7),
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Row(
        children: [
          Icon(Icons.sync_rounded, color: primaryColor),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'O status será atualizado automaticamente '
              'pelo restaurante.',
              style: TextStyle(
                color: primaryColor,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInformationRow({
    required String label,
    required String value,
    bool highlighted = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF74818A))),
        const SizedBox(width: 15),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: highlighted ? accentDarkColor : primaryColor,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorMessage({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF94A0A7), size: 68),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: primaryColor,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF66757E), height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class InfinitePayResumePaymentCard extends StatefulWidget {
  final String orderId;
  final Future<void> Function(String orderId)? onResumePayment;

  const InfinitePayResumePaymentCard({
    super.key,
    required this.orderId,
    this.onResumePayment,
  });

  @override
  State<InfinitePayResumePaymentCard> createState() =>
      _InfinitePayResumePaymentCardState();
}

class _InfinitePayResumePaymentCardState
    extends State<InfinitePayResumePaymentCard> {
  bool _busy = false;
  bool _blocked = false;
  String? _error;

  Future<void> _resumePayment() async {
    if (_busy || _blocked) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final resume = widget.onResumePayment;
      if (resume != null) {
        await resume(widget.orderId);
      } else {
        final checkout = await InfinitePayCheckoutService().createCheckout(
          orderId: widget.orderId,
        );
        if (!mounted) return;
        final opened = await launchUrl(checkout, webOnlyWindowName: '_self');
        if (!opened) {
          throw const InfinitePayCheckoutException(
            'Não foi possível abrir a InfinitePay. Tente novamente neste pedido.',
          );
        }
      }
    } on InfinitePayCheckoutException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _blocked = const {
          'attempt_in_progress',
          'checkout_expired',
          'order_not_pending',
        }.contains(error.code);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Não foi possível consultar o pagamento. Verifique sua conexão '
            'e tente novamente neste mesmo pedido.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4DC),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFF0D58B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pagamento pela InfinitePay',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 8),
          const Text(
            'Se ainda não concluiu o pagamento, continue com este mesmo pedido. '
            'Se já pagou, aguarde a confirmação automática antes de tentar novamente.',
            style: TextStyle(height: 1.4),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              semanticsLabel: 'Aviso sobre o pagamento: $_error',
              style: const TextStyle(color: Color(0xFFB42318), height: 1.4),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy || _blocked ? null : _resumePayment,
            style: FilledButton.styleFrom(
              backgroundColor: OrderTrackingScreen.primaryColor,
              foregroundColor: Colors.white,
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.open_in_new_rounded),
            label: Text(
              _busy
                  ? 'Consultando pagamento...'
                  : _blocked
                  ? 'Aguarde a conferência do pedido'
                  : 'Continuar na InfinitePay',
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderStatus {
  final String title;
  final String description;
  final IconData icon;

  const _OrderStatus({
    required this.title,
    required this.description,
    required this.icon,
  });
}
