import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'order_tracking_screen.dart';

// Identidade visual oficial do Mané Delivery.
const Color _surfaceColor = Colors.white;
const Color _surfaceSoftColor = Color(0xFFF7F7F7);

const Color _accentColor = Color(0xFFFFC400);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);

const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _borderColor = Color(0xFFE8E8E8);
const Color _successColor = Color(0xFF43C77A);

class OrderStatus {
  static const String awaitingPayment = 'Aguardando pagamento';

  static const String awaitingPixConfirmation = 'Aguardando confirmação do Pix';

  static const String awaitingConfirmation = 'Aguardando confirmação';

  static const String confirmed = 'Confirmado';
  static const String preparing = 'Preparando';

  static const String outForDelivery = 'Saiu para entrega';

  static const String delivered = 'Entregue';
  static const String canceled = 'Cancelado';

  static const List<String> values = [
    confirmed,
    preparing,
    outForDelivery,
    delivered,
  ];

  static String normalize(String? status) {
    final normalized = status?.trim().toLowerCase();

    switch (normalized) {
      case 'aguardando pagamento':
        return awaitingPayment;

      case 'aguardando confirmação do pix':
      case 'aguardando confirmacao do pix':
      case 'pagamento informado pelo cliente':
        return awaitingPixConfirmation;

      case 'aguardando confirmação':
      case 'aguardando confirmacao':
        return awaitingConfirmation;

      case 'confirmado':
        return confirmed;

      case 'preparando':
      case 'em preparo':
        return preparing;

      case 'saiu para entrega':
      case 'a caminho':
      case 'em rota':
        return outForDelivery;

      case 'entregue':
      case 'finalizado':
      case 'concluído':
      case 'concluido':
        return delivered;

      case 'cancelado':
      case 'cancelada':
        return canceled;

      default:
        return awaitingConfirmation;
    }
  }

  static String next(String currentStatus) {
    final current = normalize(currentStatus);

    if (current == canceled) {
      return canceled;
    }

    final currentIndex = values.indexOf(current);

    if (currentIndex == -1 || currentIndex == values.length - 1) {
      return current;
    }

    return values[currentIndex + 1];
  }
}

class OrderRecord {
  final String id;
  final String restaurantName;
  final double total;
  final String paymentMethod;
  final String deliveryAddress;
  final DateTime createdAt;
  final String status;

  const OrderRecord({
    required this.id,
    required this.restaurantName,
    required this.total,
    required this.paymentMethod,
    required this.deliveryAddress,
    required this.createdAt,
    required this.status,
  });

  OrderRecord copyWith({
    String? id,
    String? restaurantName,
    double? total,
    String? paymentMethod,
    String? deliveryAddress,
    DateTime? createdAt,
    String? status,
  }) {
    return OrderRecord(
      id: id ?? this.id,
      restaurantName: restaurantName ?? this.restaurantName,
      total: total ?? this.total,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'restaurantName': restaurantName,
      'total': total,
      'paymentMethod': paymentMethod,
      'deliveryAddress': deliveryAddress,
      'createdAt': createdAt.toIso8601String(),
      'status': OrderStatus.normalize(status),
    };
  }

  factory OrderRecord.fromJson(Map<String, dynamic> json) {
    return OrderRecord(
      id: json['id'] as String? ?? '#000000',
      restaurantName: json['restaurantName'] as String? ?? 'Restaurante',
      total: (json['total'] as num?)?.toDouble() ?? 0,
      paymentMethod: json['paymentMethod'] as String? ?? 'Não informado',
      deliveryAddress: json['deliveryAddress'] as String? ?? 'Não informado',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      status: OrderStatus.normalize(json['status'] as String?),
    );
  }
}

class OrderStore {
  static const String _storageKey = 'fami_ai_orders';

  static final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  static final ValueNotifier<List<OrderRecord>> orders =
      ValueNotifier<List<OrderRecord>>([]);

  static bool _loaded = false;

  static Future<void> loadOrders() async {
    if (_loaded) return;

    try {
      final savedOrders = await _preferences.getString(_storageKey);

      if (savedOrders == null || savedOrders.isEmpty) {
        orders.value = [];
        _loaded = true;
        return;
      }

      final decoded = jsonDecode(savedOrders);

      if (decoded is! List) {
        orders.value = [];
        _loaded = true;
        return;
      }

      final loadedOrders = decoded
          .whereType<Map>()
          .map((item) => OrderRecord.fromJson(Map<String, dynamic>.from(item)))
          .toList();

      loadedOrders.sort(
        (first, second) => second.createdAt.compareTo(first.createdAt),
      );

      orders.value = loadedOrders;
    } catch (error) {
      orders.value = [];
    }

    _loaded = true;
  }

  static Future<void> addOrder(OrderRecord order) async {
    await loadOrders();

    final normalizedOrder = order.copyWith(
      status: OrderStatus.normalize(order.status),
    );

    orders.value = [
      normalizedOrder,
      ...orders.value.where((existing) => existing.id != normalizedOrder.id),
    ];

    await _saveOrders();
  }

  static Future<void> updateOrderStatus(
    String orderId,
    String newStatus,
  ) async {
    await loadOrders();

    final normalizedStatus = OrderStatus.normalize(newStatus);

    var orderFound = false;

    final updatedOrders = orders.value.map((order) {
      if (order.id != orderId) {
        return order;
      }

      orderFound = true;

      return order.copyWith(status: normalizedStatus);
    }).toList();

    if (!orderFound) return;

    orders.value = updatedOrders;

    await _saveOrders();
  }

  static Future<String?> advanceOrderStatus(String orderId) async {
    await loadOrders();

    OrderRecord? selectedOrder;

    for (final order in orders.value) {
      if (order.id == orderId) {
        selectedOrder = order;
        break;
      }
    }

    if (selectedOrder == null) {
      return null;
    }

    final newStatus = OrderStatus.next(selectedOrder.status);

    await updateOrderStatus(orderId, newStatus);

    return newStatus;
  }

  static Future<void> _saveOrders() async {
    final encodedOrders = jsonEncode(
      orders.value.map((order) => order.toJson()).toList(),
    );

    await _preferences.setString(_storageKey, encodedOrders);
  }

  static Future<void> clearOrders() async {
    orders.value = [];
    _loaded = true;

    await _preferences.remove(_storageKey);
  }
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  String _formatPrice(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$day/$month às $hour:$minute';
  }

  OrderRecord _orderFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final createdAtValue = data['createdAt'] ?? data['createdAtClient'];

    DateTime createdAt;
    if (createdAtValue is Timestamp) {
      createdAt = createdAtValue.toDate().toLocal();
    } else {
      createdAt = DateTime.now();
    }

    final totalValue = data['total'];

    return OrderRecord(
      id: data['orderId']?.toString() ?? '#${document.id}',
      restaurantName: data['restaurantName']?.toString() ?? 'Restaurante',
      total: totalValue is num ? totalValue.toDouble() : 0,
      paymentMethod: data['paymentMethod']?.toString() ?? 'Não informado',
      deliveryAddress: data['deliveryAddress']?.toString() ?? 'Não informado',
      createdAt: createdAt,
      status: OrderStatus.normalize(data['status']?.toString()),
    );
  }

  _OrderStatusStyle _getStatusStyle(String status) {
    switch (OrderStatus.normalize(status)) {
      case OrderStatus.awaitingPayment:
        return const _OrderStatusStyle(
          label: OrderStatus.awaitingPayment,
          color: _accentColor,
          backgroundColor: Color(0xFFFFF4C2),
          icon: Icons.pix_rounded,
        );
      case OrderStatus.awaitingPixConfirmation:
        return const _OrderStatusStyle(
          label: OrderStatus.awaitingPixConfirmation,
          color: _accentColor,
          backgroundColor: Color(0xFFFFF4C2),
          icon: Icons.hourglass_top_rounded,
        );
      case OrderStatus.awaitingConfirmation:
        return const _OrderStatusStyle(
          label: OrderStatus.awaitingConfirmation,
          color: Color(0xFF1C1C1C),
          backgroundColor: Color(0xFFF1F1F1),
          icon: Icons.schedule_rounded,
        );
      case OrderStatus.confirmed:
        return const _OrderStatusStyle(
          label: OrderStatus.confirmed,
          color: Color(0xFF1C1C1C),
          backgroundColor: Color(0xFFF1F1F1),
          icon: Icons.check_circle_outline_rounded,
        );
      case OrderStatus.preparing:
        return const _OrderStatusStyle(
          label: OrderStatus.preparing,
          color: _accentColor,
          backgroundColor: Color(0xFFFFF4C2),
          icon: Icons.restaurant_menu_rounded,
        );
      case OrderStatus.outForDelivery:
        return const _OrderStatusStyle(
          label: OrderStatus.outForDelivery,
          color: Color(0xFF77BDFB),
          backgroundColor: Color(0xFF10263A),
          icon: Icons.delivery_dining_rounded,
        );
      case OrderStatus.delivered:
        return const _OrderStatusStyle(
          label: OrderStatus.delivered,
          color: _successColor,
          backgroundColor: Color(0xFF0C2B1B),
          icon: Icons.check_circle_rounded,
        );
      case OrderStatus.canceled:
        return const _OrderStatusStyle(
          label: OrderStatus.canceled,
          color: Color(0xFFFF7E76),
          backgroundColor: Color(0xFF341514),
          icon: Icons.cancel_rounded,
        );
      default:
        return const _OrderStatusStyle(
          label: OrderStatus.awaitingConfirmation,
          color: Color(0xFF1C1C1C),
          backgroundColor: Color(0xFFF1F1F1),
          icon: Icons.schedule_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: user == null
                  ? _buildMessage(
                      icon: Icons.person_off_outlined,
                      title: 'Cliente não identificado',
                      message: 'Feche e abra o aplicativo novamente.',
                    )
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('pedidos')
                          .where('customerId', isEqualTo: user.uid)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return _buildMessage(
                            icon: Icons.cloud_off_rounded,
                            title: 'Não foi possível carregar os pedidos',
                            message:
                                'Verifique a conexão e as regras do Firebase.',
                          );
                        }

                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: _accentColor,
                            ),
                          );
                        }

                        final documents = [...?snapshot.data?.docs];
                        final orders = documents.map(_orderFromDocument).toList()
                          ..sort(
                            (first, second) => second.createdAt.compareTo(
                              first.createdAt,
                            ),
                          );

                        if (orders.isEmpty) return _buildEmptyState();

                        return _buildOrdersList(orders);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _accentColor,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33FFC400),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              color: Color(0xFF05090D),
              size: 26,
            ),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Meus pedidos',
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 26,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Acompanhe tudo em tempo real',
                  style: TextStyle(
                    color: _mutedColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _surfaceSoftColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderColor),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bolt_rounded, color: _accentColor, size: 17),
                SizedBox(width: 4),
                Text(
                  'Ao vivo',
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersList(List<OrderRecord> orders) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildSummaryCard(orders),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Histórico',
                style: TextStyle(
                  color: _textColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _surfaceSoftColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _borderColor),
              ),
              child: Text(
                '${orders.length}',
                style: const TextStyle(
                  color: _accentColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...orders.map(
          (order) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildOrderCard(context, order),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(List<OrderRecord> orders) {
    final activeOrders = orders.where((order) {
      final status = OrderStatus.normalize(order.status);
      return status != OrderStatus.delivered && status != OrderStatus.canceled;
    }).length;

    final deliveredOrders = orders.where((order) {
      return OrderStatus.normalize(order.status) == OrderStatus.delivered;
    }).length;

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x44000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _SummaryMetric(
              icon: Icons.local_fire_department_rounded,
              value: '$activeOrders',
              label: 'Em andamento',
              highlighted: true,
            ),
          ),
          Container(width: 1, height: 46, color: _borderColor),
          Expanded(
            child: _SummaryMetric(
              icon: Icons.check_circle_rounded,
              value: '$deliveredOrders',
              label: 'Entregues',
            ),
          ),
          Container(width: 1, height: 46, color: _borderColor),
          Expanded(
            child: _SummaryMetric(
              icon: Icons.receipt_long_rounded,
              value: '${orders.length}',
              label: 'Total',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(30, 30, 30, 120),
        child: Column(
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: _surfaceColor,
                shape: BoxShape.circle,
                border: Border.all(color: _borderColor),
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                color: _accentColor,
                size: 50,
              ),
            ),
            const SizedBox(height: 21),
            const Text(
              'Nenhum pedido ainda',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _textColor,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Quando você fizer um pedido, ele aparecerá aqui para acompanhamento.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _mutedColor,
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, OrderRecord order) {
    final statusStyle = _getStatusStyle(order.status);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (context) {
                return OrderTrackingScreen(
                  orderId: order.id,
                  restaurantName: order.restaurantName,
                  total: order.total,
                  paymentMethod: order.paymentMethod,
                  deliveryAddress: order.deliveryAddress,
                  initialStatus: order.status,
                );
              },
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _surfaceColor,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _borderColor),
            boxShadow: const [
              BoxShadow(
                color: Color(0x3D000000),
                blurRadius: 16,
                offset: Offset(0, 7),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: _accentColor,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.restaurant_rounded,
                      color: Color(0xFF05090D),
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.restaurantName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _textColor,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pedido ${order.id}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildUnreadChatBadge(order.id),
                  const SizedBox(width: 7),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: _accentColor,
                    size: 25,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: _borderColor),
              const SizedBox(height: 13),
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: statusStyle.backgroundColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: statusStyle.color.withValues(alpha: 0.20),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            statusStyle.icon,
                            color: statusStyle.color,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusStyle.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: statusStyle.color,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _formatPrice(order.total),
                    style: const TextStyle(
                      color: _accentColor,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    color: _mutedColor,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _formatDate(order.createdAt),
                      style: const TextStyle(
                        color: _mutedColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _accentColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Acompanhar',
                      style: TextStyle(
                        color: Color(0xFF05090D),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnreadChatBadge(String orderId) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('pedidos')
          .doc(orderId)
          .collection('mensagens')
          .snapshots(),
      builder: (context, snapshot) {
        final unreadCount =
            snapshot.data?.docs.where((document) {
              final data = document.data();
              return data['senderType'] == 'restaurant' &&
                  data['readByCustomer'] != true;
            }).length ??
            0;

        if (unreadCount == 0) return const SizedBox.shrink();

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF351514),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF62302C)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_rounded,
                color: Color(0xFFFF7E76),
                size: 14,
              ),
              const SizedBox(width: 4),
              Text(
                unreadCount > 9 ? '9+' : '$unreadCount',
                style: const TextStyle(
                  color: Color(0xFFFFA099),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 30, 30, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: _surfaceColor,
                shape: BoxShape.circle,
                border: Border.all(color: _borderColor),
              ),
              child: Icon(icon, color: _accentColor, size: 49),
            ),
            const SizedBox(height: 19),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _textColor,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _mutedColor,
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final bool highlighted;

  const _SummaryMetric({
    required this.icon,
    required this.value,
    required this.label,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? _accentColor : _textColor;

    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _OrderStatusStyle {
  final String label;
  final Color color;
  final Color backgroundColor;
  final IconData icon;

  const _OrderStatusStyle({
    required this.label,
    required this.color,
    required this.backgroundColor,
    required this.icon,
  });
}
