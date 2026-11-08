import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/product.dart';
import 'restaurant_push_dispatcher.dart';

class FirebaseOrderService {
  FirebaseOrderService._();

  static const String _deliveryDescriptionMarker =
      '[[MANE_DELIVERY_DESCRIPTION]]';

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Simulations are isolated from live restaurant orders and push notifications.
  static Future<void> createMercadoPagoTestOrder({
    required String orderId,
    required String restaurantId,
    required List<ItemCarrinho> items,
    required int itemCount,
    required double subtotal,
    required double deliveryFee,
    required double total,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Cliente sem autenticação.');
    final reference = _firestore
        .collection('mercadopago_test_orders')
        .doc(orderId);
    final existing = await reference.get(
      const GetOptions(source: Source.server),
    );
    if (existing.exists) {
      if (existing.data()?['customerId'] != user.uid ||
          existing.data()?['restaurantId'] != restaurantId) {
        throw StateError('Não foi possível conferir a simulação anterior.');
      }
      return;
    }
    await reference.set({
      'orderId': orderId,
      'customerId': user.uid,
      'restaurantId': restaurantId,
      'items': items.map(_convertCartItem).toList(),
      'itemCount': itemCount,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'discount': 0,
      'total': total,
      'paymentMethod': 'Mercado Pago (teste)',
      'testMode': true,
      'status': 'Aguardando pagamento',
      'paymentStatus': 'Aguardando pagamento',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static String _cleanDeliveryAddress(String value) {
    final markerIndex = value.indexOf(_deliveryDescriptionMarker);

    if (markerIndex < 0) {
      return value.trim();
    }

    return value.substring(0, markerIndex).trim();
  }

  static String _resolveDeliveryDescription({
    required String deliveryAddress,
    required String providedDescription,
  }) {
    final description = providedDescription.trim();

    if (description.isNotEmpty) {
      return description;
    }

    final markerIndex = deliveryAddress.indexOf(_deliveryDescriptionMarker);

    if (markerIndex < 0) {
      return '';
    }

    return deliveryAddress
        .substring(markerIndex + _deliveryDescriptionMarker.length)
        .trim();
  }

  static CollectionReference<Map<String, dynamic>> get _ordersCollection {
    return _firestore.collection('pedidos');
  }

  static Future<Map<String, String>> _loadCustomerProfile(String userId) async {
    try {
      final document = await _firestore
          .collection('customer_profiles')
          .doc(userId)
          .get();

      final data = document.data();

      return {
        'name': data?['name']?.toString().trim() ?? '',
        'phone': data?['phone']?.toString().trim() ?? '',
      };
    } catch (error) {
      return {'name': '', 'phone': ''};
    }
  }

  static bool _isPix(String paymentMethod) {
    return paymentMethod.trim().toLowerCase() == 'pix';
  }

  static bool _requiresOnlinePayment(String paymentMethod) {
    return _isPix(paymentMethod) || paymentMethod == 'InfinitePay' || paymentMethod == 'Mercado Pago';
  }

  static Future<String> _resolveRestaurantId({
    required String providedRestaurantId,
    required String restaurantName,
  }) async {
    final directId = providedRestaurantId.trim();

    if (directId.isNotEmpty) {
      return directId;
    }

    final normalizedName = restaurantName.trim();

    if (normalizedName.isEmpty) {
      throw StateError('Restaurante não informado.');
    }

    Future<String?> findByField(String fieldName) async {
      final query = await _firestore
          .collection('restaurantes')
          .where(fieldName, isEqualTo: normalizedName)
          .limit(1)
          .get();

      if (query.docs.isEmpty) {
        return null;
      }

      final document = query.docs.first;
      final data = document.data();
      final savedId = data['restaurantId']?.toString().trim() ?? '';

      return savedId.isNotEmpty ? savedId : document.id;
    }

    final idByName = await findByField('name');

    if (idByName != null && idByName.isNotEmpty) {
      return idByName;
    }

    final idByRestaurantName = await findByField('restaurantName');

    if (idByRestaurantName != null && idByRestaurantName.isNotEmpty) {
      return idByRestaurantName;
    }

    throw StateError(
      'Não foi possível identificar o restaurante "$normalizedName".',
    );
  }

  static Future<void> createOrder({
    required String orderId,

    // Este parâmetro existe para receber o ID real do restaurante.
    // O valor padrão mantém compatibilidade com telas antigas.
    String restaurantId = '',

    required String restaurantName,
    required List<ItemCarrinho> items,
    required int itemCount,
    required double subtotal,
    required double deliveryFee,
    required double discount,
    required double total,
    required String paymentMethod,
    required String deliveryAddress,
    String deliveryDescription = '',
    required DateTime createdAt,
  }) async {
    if (paymentMethod == 'Mercado Pago (teste)') {
      throw StateError('Simulações não podem criar pedidos reais.');
    }
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('Cliente não autenticado.');
    }

    final customerProfile = await _loadCustomerProfile(user.uid);

    final customerName = customerProfile['name'] ?? '';
    final customerPhone = customerProfile['phone'] ?? '';

    final documentId = orderId.replaceAll('#', '');

    final resolvedRestaurantId = await _resolveRestaurantId(
      providedRestaurantId: restaurantId,
      restaurantName: restaurantName,
    );

    final paymentPendingOnline = _requiresOnlinePayment(paymentMethod);

    final initialStatus = paymentPendingOnline
        ? 'Aguardando pagamento'
        : 'Aguardando confirmação';

    final cleanDeliveryAddress = _cleanDeliveryAddress(deliveryAddress);
    final resolvedDeliveryDescription = _resolveDeliveryDescription(
      deliveryAddress: deliveryAddress,
      providedDescription: deliveryDescription,
    );

    final orderData = <String, dynamic>{
      'orderId': orderId,
      'customerId': user.uid,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'restaurantId': resolvedRestaurantId,
      'restaurantName': restaurantName,
      'items': items.map(_convertCartItem).toList(),
      'itemCount': itemCount,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'discount': discount,
      'total': total,
      'paymentMethod': paymentMethod,
      'deliveryAddress': cleanDeliveryAddress,
      'deliveryDescription': resolvedDeliveryDescription,
      'status': initialStatus,
      'paymentStatus': paymentPendingOnline
          ? 'Aguardando pagamento'
          : 'Pagamento na entrega',
      'createdAt': FieldValue.serverTimestamp(),
      'createdAtClient': Timestamp.fromDate(createdAt),
      'updatedAt': FieldValue.serverTimestamp(),
      'source': 'customer_app',
    };

    try {
      await _ordersCollection.doc(documentId).set(orderData);
      if (paymentMethod != 'InfinitePay' && paymentMethod != 'Mercado Pago') {
        RestaurantPushDispatcher.notify(documentId);
      }
    } on FirebaseException catch (error) {
      // A retry can be denied because the first creation already succeeded.
      // Reuse that order, including any status advanced by the restaurant.
      if (error.code == 'permission-denied') {
        try {
          final existing = await _ordersCollection.doc(documentId).get();
          final data = existing.data();
          if (existing.exists &&
              data?['customerId'] == user.uid &&
              data?['orderId'] == orderId &&
              data?['restaurantId'] == resolvedRestaurantId &&
              data?['paymentMethod'] == paymentMethod) {
            if (paymentMethod != 'InfinitePay' && paymentMethod != 'Mercado Pago') {
              RestaurantPushDispatcher.notify(documentId);
            }
            return;
          }
        } catch (_) {
          // Preserve the original error if recovery cannot be verified.
        }
      }
      rethrow;
    }
  }

  static Future<void> createReportedPixOrder({
    required String orderId,
    String restaurantId = '',
    required String restaurantName,
    required List<ItemCarrinho> items,
    required int itemCount,
    required double subtotal,
    required double deliveryFee,
    required double discount,
    required double total,
    required String paymentMethod,
    required String deliveryAddress,
    String deliveryDescription = '',
    required DateTime createdAt,
  }) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('Cliente não autenticado.');
    }

    if (!_isPix(paymentMethod)) {
      throw StateError('A forma de pagamento informada não é Pix.');
    }

    final customerProfile = await _loadCustomerProfile(user.uid);
    final customerName = customerProfile['name'] ?? '';
    final customerPhone = customerProfile['phone'] ?? '';

    final documentId = orderId.replaceAll('#', '');
    final orderReference = _ordersCollection.doc(documentId);

    final resolvedRestaurantId = await _resolveRestaurantId(
      providedRestaurantId: restaurantId,
      restaurantName: restaurantName,
    );

    final cleanDeliveryAddress = _cleanDeliveryAddress(deliveryAddress);
    final resolvedDeliveryDescription = _resolveDeliveryDescription(
      deliveryAddress: deliveryAddress,
      providedDescription: deliveryDescription,
    );

    final orderData = <String, dynamic>{
      'orderId': orderId,
      'customerId': user.uid,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'restaurantId': resolvedRestaurantId,
      'restaurantName': restaurantName,
      'items': items.map(_convertCartItem).toList(),
      'itemCount': itemCount,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'discount': discount,
      'total': total,
      'paymentMethod': 'Pix',
      'deliveryAddress': cleanDeliveryAddress,
      'deliveryDescription': resolvedDeliveryDescription,
      'status': 'Aguardando confirmação do Pix',
      'paymentStatus': 'Pagamento informado pelo cliente',
      'pixPaymentReportedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'createdAtClient': Timestamp.fromDate(createdAt),
      'updatedAt': FieldValue.serverTimestamp(),
      'source': 'customer_app',
    };

    try {
      // Não faça uma leitura antes da criação. Um documento inexistente não
      // possui customerId para as regras validarem e essa leitura pode gerar
      // permission-denied mesmo quando a criação está autorizada.
      await orderReference.set(orderData);
      RestaurantPushDispatcher.notify(documentId);
    } on FirebaseException catch (error) {
      // Proteção para o caso raro em que o pedido foi salvo, mas o navegador
      // não recebeu a resposta e o cliente tentou novamente.
      if (error.code == 'permission-denied') {
        try {
          final existingDocument = await orderReference.get();
          final existingData = existingDocument.data();

          final sameCustomer =
              existingData?['customerId']?.toString() == user.uid;
          final samePayment =
              existingData?['paymentMethod']?.toString().toLowerCase() == 'pix';
          final sameOrder =
              existingData?['orderId'] == orderId &&
              existingData?['restaurantId'] == resolvedRestaurantId;

          if (existingDocument.exists &&
              sameCustomer &&
              samePayment &&
              sameOrder) {
            RestaurantPushDispatcher.notify(documentId);
            return;
          }
        } catch (_) {
          // Mantém o erro original para que a tela mostre a causa correta.
        }
      }

      rethrow;
    }
  }

  static Future<void> reportPixPayment(String orderId) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('Cliente não autenticado.');
    }

    final documentId = orderId.replaceAll('#', '');
    final orderReference = _ordersCollection.doc(documentId);

    await _firestore.runTransaction((transaction) async {
      final document = await transaction.get(orderReference);

      if (!document.exists) {
        throw StateError('Pedido não encontrado.');
      }

      final data = document.data();

      if (data == null) {
        throw StateError('Dados do pedido não encontrados.');
      }

      final customerId = data['customerId']?.toString() ?? '';
      final paymentMethod = data['paymentMethod']?.toString() ?? '';
      final currentStatus = data['status']?.toString() ?? '';

      if (customerId != user.uid) {
        throw StateError('Este pedido não pertence ao cliente conectado.');
      }

      if (!_isPix(paymentMethod)) {
        throw StateError('Este pedido não utiliza pagamento via Pix.');
      }

      if (currentStatus == 'Aguardando confirmação do Pix') {
        return;
      }

      if (currentStatus != 'Aguardando pagamento') {
        throw StateError(
          'O pagamento deste pedido não pode ser informado agora.',
        );
      }

      transaction.update(orderReference, {
        'status': 'Aguardando confirmação do Pix',
        'paymentStatus': 'Pagamento informado pelo cliente',
        'pixPaymentReportedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> watchOrder(
    String orderId,
  ) {
    final documentId = orderId.replaceAll('#', '');

    return _ordersCollection.doc(documentId).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> watchRestaurantOrders(
    String restaurantName,
  ) {
    final restaurantId = _createRestaurantId(restaurantName);

    return _ordersCollection
        .where('restaurantId', isEqualTo: restaurantId)
        .snapshots();
  }

  static Map<String, dynamic> _convertCartItem(ItemCarrinho item) {
    return {
      'productId': item.produto.id,
      'name': item.produto.nome,
      'description': item.produto.descricao,
      'category': item.produto.categoria,
      'imageUrl': item.produto.imagem,
      'basePrice': item.produto.preco,
      'quantity': item.quantidade,
      'extras': item.adicionaisSelecionados
          .map(
            (extra) => {
              'id': extra.id,
              'name': extra.nome,
              'price': extra.preco,
            },
          )
          .toList(),
      'extrasPrice': item.valorAdicionais,
      'unitPrice': item.valorUnitario,
      'totalPrice': item.valorTotal,
      'observation': item.observacao,
    };
  }

  static String _createRestaurantId(String restaurantName) {
    var normalized = restaurantName.toLowerCase().trim();

    normalized = normalized
        .replaceAll(RegExp('[áàãâä]'), 'a')
        .replaceAll(RegExp('[éèêë]'), 'e')
        .replaceAll(RegExp('[íìîï]'), 'i')
        .replaceAll(RegExp('[óòõôö]'), 'o')
        .replaceAll(RegExp('[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r"['’`´]"), '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    if (normalized.isEmpty) {
      return 'restaurante';
    }

    return normalized;
  }
}
