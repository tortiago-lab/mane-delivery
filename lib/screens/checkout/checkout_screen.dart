import '../../services/customer_profile_validation.dart';
import 'dart:async';
import 'dart:convert';

import '../../services/mercadopago_checkout_service.dart';
import 'mercadopago_test_screen.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/product.dart';
import '../../services/neighborhood_delivery_fees.dart';
import '../../services/firebase_order_service.dart';
import '../../services/pending_infinitepay_order_store.dart';
import '../../services/infinitepay_checkout_service.dart';
import '../../services/delivery_fee_resolver.dart';
import '../orders/order_tracking_screen.dart';
import '../orders/orders_screen.dart';
import '../profile/profile_screen.dart';
import 'pix_payment_screen.dart';
import '../../widgets/checkout/checkout_footer_layout.dart';
import '../../widgets/checkout/payment_method_sheet.dart';

const Color _primaryColor = Color(0xFF1C1C1C);
const Color _accentColor = Color(0xFFFFC400);
const Color _backgroundColor = Color(0xFFF7F7F7);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);
const Color _successColor = Color(0xFF218C4A);

// Public endpoint only; charging still requires server and merchant approval.
const String _infinitePayWorkerUrl =
    InfinitePayCheckoutService.configuredWorkerUrl;

enum CheckoutResult { canceled, submitted }

class CheckoutScreen extends StatefulWidget {
  final String restaurantId;
  final String restaurantName;
  final int itemCount;
  final double subtotal;
  final double deliveryFee;
  final List<ItemCarrinho> items;

  const CheckoutScreen({
    super.key,
    this.restaurantId = '',
    required this.restaurantName,
    required this.itemCount,
    required this.subtotal,
    required this.deliveryFee,
    this.items = const [],
  });

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const String _deliveryDescriptionMarker =
      '[[MANE_DELIVERY_DESCRIPTION]]';

  final TextEditingController _couponController = TextEditingController();
  final TextEditingController _deliveryDescriptionController =
      TextEditingController();

  String? _customerName;
  String? _customerPhone;
  String? _deliveryAddress;
  String? _paymentMethod;
  String? _restaurantWhatsapp;

  _AddressData? _addressData;

  Map<String, double> _deliveryFees = <String, double>{};
  String? _selectedDeliveryNeighborhood;
  double? _selectedDeliveryFee;

  double _discount = 0;

  bool _loadingProfile = true;
  bool _loadingDeliveryFees = true;
  bool _deliveryFeesLoadFailed = false;
  bool _profileComplete = false;
  bool _addressFromProfile = false;
  bool _couponApplied = false;
  bool _infinitePayEnabled = false;
  String _infinitePayAvailabilityMessage = 'Verificando disponibilidade...';
  bool _confirmingOrder = false;
  bool _pixFlowActive = false;

  OrderRecord? _registeredOrder;
  OrderRecord? _pendingDeliveryOrder;
  Future<OrderRecord>? _orderSubmission;
  Future<void> Function()? _persistDeliveryOrder;
  OrderRecord? _pendingPixOrder;
  OrderRecord? _pendingMercadoPagoOrder;

  @override
  void initState() {
    super.initState();
    _loadDeliveryFees();
    _loadCustomerProfile();
    _loadRestaurantWhatsapp();
    _loadInfinitePayAvailability();
  }

  @override
  void dispose() {
    _couponController.dispose();
    _deliveryDescriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadInfinitePayAvailability() async {
    final restaurantId = widget.restaurantId.trim();
    if (_infinitePayWorkerUrl.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _infinitePayEnabled = false;
          _infinitePayAvailabilityMessage =
              'Disponível após atualização do aplicativo.';
        });
      }
      return;
    }
    if (restaurantId.isEmpty) {
      if (mounted) {
        setState(() {
          _infinitePayEnabled = false;
          _infinitePayAvailabilityMessage = 'Restaurante não identificado.';
        });
      }
      return;
    }
    try {
      // Sempre consultar o servidor. Uma leitura do cache pode conter
      // a configuração antiga, antes da aprovação administrativa da loja.
      final snapshot = await FirebaseFirestore.instance
          .collection('restaurantes')
          .doc(restaurantId)
          .get(const GetOptions(source: Source.server));
      if (!mounted) return;
      final data = snapshot.data() ?? <String, dynamic>{};
      final handle = data['infinitePayHandle']?.toString().trim() ?? '';
      final verifiedHandle =
          data['infinitePayVerifiedHandle']?.toString().trim() ?? '';
      final approved =
          data['infinitePayEnabled'] == true &&
          handle.isNotEmpty &&
          verifiedHandle == handle &&
          data['active'] != false;
      var serverReady = false;
      if (approved) {
        final response = await http
            .get(Uri.parse(_infinitePayWorkerUrl).resolve('/health'))
            .timeout(const Duration(seconds: 8));
        final health = response.statusCode == 200
            ? jsonDecode(response.body)
            : null;
        serverReady =
            health is Map &&
            health['service'] == 'mane-delivery-pagamentos' &&
            health['livePaymentsEnabled'] == true;
      }
      if (!mounted) return;
      setState(() {
        _infinitePayEnabled = approved && serverReady;
        _infinitePayAvailabilityMessage = approved && !serverReady
            ? 'Pagamentos online ainda não ativados pelo administrador.'
            : approved
            ? 'Pix ou cartão com confirmação automática'
            : !snapshot.exists
            ? 'Cadastro do restaurante não localizado.'
            : data['infinitePayEnabled'] != true
            ? 'Aguardando ativação pelo administrador.'
            : handle.isEmpty || verifiedHandle != handle
            ? 'Aguardando verificação da conta recebedora.'
            : 'Indisponível para este restaurante.';
      });
    } on FirebaseException catch (error) {
      debugPrint(
        'InfinitePay: falha ao consultar restaurante $restaurantId: ${error.code}',
      );
      if (mounted) {
        setState(() {
          _infinitePayEnabled = false;
          _infinitePayAvailabilityMessage =
              'Não foi possível consultar a configuração. Tente novamente.';
        });
      }
    } catch (error) {
      debugPrint('InfinitePay: indisponível para $restaurantId: $error');
      if (mounted) {
        setState(() {
          _infinitePayEnabled = false;
          _infinitePayAvailabilityMessage =
              'Não foi possível consultar a configuração. Tente novamente.';
        });
      }
    }
  }

  bool get _usesNeighborhoodDeliveryFees => _deliveryFees.isNotEmpty;

  bool get _deliveryFeeSelected {
    return !_loadingProfile &&
        !_loadingDeliveryFees &&
        !_deliveryFeesLoadFailed &&
        _hasAddress &&
        (!_usesNeighborhoodDeliveryFees || _selectedDeliveryFee != null);
  }

  double get _effectiveDeliveryFee {
    if (_usesNeighborhoodDeliveryFees) {
      return _selectedDeliveryFee ?? 0;
    }

    return widget.deliveryFee;
  }

  double get _total {
    final value = widget.subtotal + _effectiveDeliveryFee - _discount;
    return value < 0 ? 0 : value;
  }

  bool get _hasAddress {
    return _deliveryAddress != null && _deliveryAddress!.trim().isNotEmpty;
  }

  bool get _hasPayment {
    return _paymentMethod != null && _paymentMethod!.trim().isNotEmpty;
  }

  String get _pixDeliveryAddress {
    final address = _deliveryAddress?.trim() ?? '';
    final description = _deliveryDescriptionController.text.trim();

    if (description.isEmpty) {
      return address;
    }

    // O arquivo Pix original continua intacto. A descrição viaja junto com
    // o endereço e é separada novamente pelo FirebaseOrderService ao salvar.
    return '$address\n$_deliveryDescriptionMarker$description';
  }

  String _formatPrice(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  String _formatPhone(String value) {
    final phone = value.replaceAll(RegExp(r'\D'), '');

    if (phone.length == 11) {
      return '(${phone.substring(0, 2)}) '
          '${phone.substring(2, 7)}-'
          '${phone.substring(7)}';
    }

    if (phone.length == 10) {
      return '(${phone.substring(0, 2)}) '
          '${phone.substring(2, 6)}-'
          '${phone.substring(6)}';
    }

    return value;
  }

  String _onlyDigits(String value) {
    return value.replaceAll(RegExp(r'\D'), '');
  }

  String? _extractRestaurantWhatsapp(Map<String, dynamic>? data) {
    if (data == null) {
      return null;
    }

    final candidates = <dynamic>[
      data['whatsapp'],
      data['whatsappNumber'],
      data['phone'],
      data['phoneNumber'],
      data['telefone'],
      data['celular'],
    ];

    for (final value in candidates) {
      final digits = _onlyDigits(value?.toString() ?? '');

      if (digits.length >= 10) {
        return digits;
      }
    }

    return null;
  }

  String? _fallbackRestaurantWhatsapp() {
    final normalizedId = _normalizeNeighborhood(widget.restaurantId);
    final normalizedName = _normalizeNeighborhood(widget.restaurantName);

    const knownWhatsapps = <String, String>{
      'doce-sonho': '48988672691',
      'hm-acai': '48998498823',
      'h-m-acai': '48998498823',
      'hm-batata': '48998498823',
      'h-m-batata': '48998498823',
    };

    return knownWhatsapps[normalizedId] ?? knownWhatsapps[normalizedName];
  }

  Future<String?> _findRestaurantWhatsapp() async {
    final firestore = FirebaseFirestore.instance;
    final restaurantId = widget.restaurantId.trim();

    final candidateDocumentIds = <String>{
      if (restaurantId.isNotEmpty) restaurantId,
      if (_normalizeNeighborhood(widget.restaurantName).isNotEmpty)
        _normalizeNeighborhood(widget.restaurantName),
    };

    for (final candidateId in candidateDocumentIds) {
      try {
        final document = await firestore
            .collection('restaurantes')
            .doc(candidateId)
            .get()
            .timeout(const Duration(seconds: 12));

        if (!document.exists) {
          continue;
        }

        final whatsapp = _extractRestaurantWhatsapp(document.data());

        if (whatsapp != null) {
          return whatsapp;
        }
      } catch (_) {
        // Se uma leitura direta falhar, tentamos as outras estratégias abaixo.
      }
    }

    try {
      final snapshot = await firestore
          .collection('restaurantes')
          .get()
          .timeout(const Duration(seconds: 12));

      for (final document in snapshot.docs) {
        if (!_restaurantDocumentMatchesCheckout(document)) {
          continue;
        }

        final whatsapp = _extractRestaurantWhatsapp(document.data());

        if (whatsapp != null) {
          return whatsapp;
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Erro ao buscar WhatsApp do restaurante: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    final fallbackWhatsapp = _fallbackRestaurantWhatsapp();

    if (fallbackWhatsapp != null) {
      debugPrint(
        'WhatsApp de fallback usado para '
        'restaurantId="${widget.restaurantId}" '
        'restaurantName="${widget.restaurantName}".',
      );
      return fallbackWhatsapp;
    }

    return null;
  }

  Future<void> _loadRestaurantWhatsapp() async {
    final whatsapp = await _findRestaurantWhatsapp();

    if (!mounted) {
      return;
    }

    _restaurantWhatsapp = whatsapp;
  }

  Map<String, List<String>> _groupedSelections(ItemCarrinho item) {
    final groups = <String, List<String>>{};

    for (final addition in item.adicionaisSelecionados) {
      final separatorIndex = addition.nome.indexOf(': ');
      if (separatorIndex <= 0) continue;

      final group = addition.nome.substring(0, separatorIndex).trim();
      final option = addition.nome.substring(separatorIndex + 2).trim();

      if (group.isEmpty || option.isEmpty) continue;
      groups.putIfAbsent(group, () => <String>[]).add(option);
    }

    return groups;
  }

  List<String> _legacyExtras(ItemCarrinho item) {
    return item.adicionaisSelecionados
        .where((addition) {
          return addition.nome.indexOf(': ') <= 0;
        })
        .map((addition) => addition.nome)
        .toList();
  }

  String _buildWhatsAppMessage(OrderRecord order) {
    final buffer = StringBuffer();
    final customerName = _customerName?.trim() ?? '';
    final customerPhone = _customerPhone?.trim() ?? '';
    final deliveryDescription = _deliveryDescriptionController.text.trim();

    buffer.writeln('*MANÉ DELIVERY*');
    buffer.writeln('*NOVO PEDIDO ${order.id}*');
    buffer.writeln();
    buffer.writeln('*Restaurante:* ${widget.restaurantName}');

    if (customerName.isNotEmpty) {
      buffer.writeln('*Cliente:* $customerName');
    }

    if (customerPhone.isNotEmpty) {
      buffer.writeln('*Telefone:* ${_formatPhone(customerPhone)}');
    }

    buffer.writeln();
    buffer.writeln('*ITENS DO PEDIDO*');

    for (final item in widget.items) {
      buffer.writeln(
        '${item.quantidade}x ${item.produto.nome} — ${_formatPrice(item.valorTotal)}',
      );

      final grouped = _groupedSelections(item);
      for (final entry in grouped.entries) {
        buffer.writeln('   ${entry.key}: ${entry.value.join(', ')}');
      }

      final extras = _legacyExtras(item);
      if (extras.isNotEmpty) {
        buffer.writeln('   + Extras: ${extras.join(', ')}');
      }

      final observation = item.observacao.trim();
      if (observation.isNotEmpty) {
        buffer.writeln('   Obs.: $observation');
      }
    }

    buffer.writeln();
    buffer.writeln('*ENTREGA*');
    buffer.writeln(_deliveryAddress?.trim() ?? 'Endereço não informado');

    final neighborhood = _selectedDeliveryNeighborhood?.trim() ?? '';
    if (neighborhood.isNotEmpty) {
      buffer.writeln('Bairro: $neighborhood');
    }

    if (deliveryDescription.isNotEmpty) {
      buffer.writeln('Referência/observação: $deliveryDescription');
    }

    buffer.writeln();
    buffer.writeln('*PAGAMENTO*');
    buffer.writeln(
      (_paymentMethod ?? order.paymentMethod).startsWith('Mercado Pago')
          ? 'Pagamento online'
          : _paymentMethod ?? order.paymentMethod,
    );
    buffer.writeln();
    buffer.writeln('Subtotal: ${_formatPrice(widget.subtotal)}');

    if (_discount > 0) {
      buffer.writeln('Desconto: - ${_formatPrice(_discount)}');
    }

    buffer.writeln(
      _effectiveDeliveryFee == 0
          ? 'Taxa de entrega: Grátis'
          : 'Taxa de entrega: ${_formatPrice(_effectiveDeliveryFee)}',
    );
    buffer.writeln('*TOTAL: ${_formatPrice(order.total)}*');

    return buffer.toString().trim();
  }

  void _openOrderTracking(OrderRecord order) {
    Navigator.pushReplacement<void, CheckoutResult>(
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
            showReceipt: true,
            restaurantId: widget.restaurantId,
            restaurantWhatsapp:
                _restaurantWhatsapp ?? _fallbackRestaurantWhatsapp(),
            whatsappMessage: _buildWhatsAppMessage(order),
          );
        },
      ),
      result: CheckoutResult.submitted,
    );
  }

  Future<User?> _ensureUser() async {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser != null) {
      return currentUser;
    }

    final credential = await FirebaseAuth.instance.signInAnonymously().timeout(
      const Duration(seconds: 12),
    );

    return credential.user;
  }

  String _normalizeNeighborhood(String value) {
    return DeliveryFeeResolver.normalize(value);
  }

  String _deliveryNeighborhoodLabel(String key) {
    final normalizedKey = _normalizeNeighborhood(key);

    const knownLabels = <String, String>{
      'monte-verde': 'Monte Verde',
      'saco-grande': 'Saco Grande',
      'joao-paulo': 'João Paulo',
    };

    final knownLabel = knownLabels[normalizedKey];

    if (knownLabel != null) {
      return knownLabel;
    }

    final words = key
        .trim()
        .replaceAll(RegExp(r'[-_]+'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();

    if (words.isEmpty) {
      return key;
    }

    return words
        .map((word) {
          if (word.length == 1) {
            return word.toUpperCase();
          }

          return '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}';
        })
        .join(' ');
  }

  void _syncDeliveryFeeWithNeighborhood(String neighborhood) {
    if (!mounted || !_usesNeighborhoodDeliveryFees) {
      return;
    }

    final matchedKey = DeliveryFeeResolver.findNeighborhoodKey(
      _deliveryFees,
      neighborhood,
    );

    setState(() {
      if (matchedKey == null) {
        _selectedDeliveryNeighborhood = null;
        _selectedDeliveryFee = null;
      } else {
        _selectedDeliveryNeighborhood = _deliveryNeighborhoodLabel(matchedKey);
        _selectedDeliveryFee = _deliveryFees[matchedKey];
      }

      _pendingPixOrder = null;
    });
  }

  Map<String, double> _extractDeliveryFees(Map<String, dynamic>? data) {
    return restaurantDeliveryFees(data);
  }

  bool _restaurantDocumentMatchesCheckout(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final targetName = _normalizeNeighborhood(widget.restaurantName);
    final targetId = _normalizeNeighborhood(widget.restaurantId);
    final documentId = _normalizeNeighborhood(document.id);
    final data = document.data();

    if (targetId.isNotEmpty && documentId == targetId) {
      return true;
    }

    if (targetName.isEmpty) {
      return false;
    }

    final candidateValues = <dynamic>[
      data['name'],
      data['restaurantName'],
      data['nome'],
      data['nomeRestaurante'],
      data['storeName'],
      data['displayName'],
    ];

    for (final value in candidateValues) {
      final candidate = _normalizeNeighborhood(value?.toString() ?? '');

      if (candidate.isNotEmpty && candidate == targetName) {
        return true;
      }
    }

    return documentId == targetName;
  }

  Future<Map<String, double>> _findDeliveryFeesForRestaurant() async {
    final firestore = FirebaseFirestore.instance;
    final restaurantId = widget.restaurantId.trim();

    // Primeiras tentativas: documento exato recebido pelo carrinho e uma
    // versão normalizada do nome do restaurante. Essas leituras funcionam até
    // quando as regras do Firestore permitem GET, mas não permitem LIST.
    final candidateDocumentIds = <String>{
      if (restaurantId.isNotEmpty) restaurantId,
      if (_normalizeNeighborhood(widget.restaurantName).isNotEmpty)
        _normalizeNeighborhood(widget.restaurantName),
    };

    for (final candidateId in candidateDocumentIds) {
      final document = await firestore
          .collection('restaurantes')
          .doc(candidateId)
          .get()
          .timeout(const Duration(seconds: 12));

      if (!document.exists) {
        continue;
      }

      return _extractDeliveryFees(document.data());
    }

    // Última tentativa: procura o restaurante pelo nome entre os documentos.
    // Isso protege o checkout quando o Firestore usa ID automático.
    final snapshot = await firestore
        .collection('restaurantes')
        .get()
        .timeout(const Duration(seconds: 12));

    for (final document in snapshot.docs) {
      if (!_restaurantDocumentMatchesCheckout(document)) {
        continue;
      }

      return _extractDeliveryFees(document.data());
    }

    throw StateError('Restaurante não encontrado para calcular a entrega.');
  }

  Future<void> _loadDeliveryFees() async {
    try {
      final loadedFees = await _findDeliveryFeesForRestaurant();

      final sortedEntries = loadedFees.entries.toList()
        ..sort((a, b) {
          final labelA = _deliveryNeighborhoodLabel(a.key);
          final labelB = _deliveryNeighborhoodLabel(b.key);
          return labelA.compareTo(labelB);
        });

      final sortedFees = <String, double>{
        for (final entry in sortedEntries) entry.key: entry.value,
      };

      if (!mounted) return;

      setState(() {
        _deliveryFees = sortedFees;
        _selectedDeliveryFee = null;
        _selectedDeliveryNeighborhood = null;
        _pendingPixOrder = null;
        _loadingDeliveryFees = false;
        _deliveryFeesLoadFailed = false;
      });

      final currentNeighborhood = _addressData?.neighborhood.trim() ?? '';

      if (currentNeighborhood.isNotEmpty && mounted) {
        _syncDeliveryFeeWithNeighborhood(currentNeighborhood);
      }
    } catch (error, stackTrace) {
      debugPrint('Erro ao carregar taxas por bairro: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      // Do not charge a fallback fee when the configured rates could not load.
      setState(() {
        _deliveryFees = <String, double>{};
        _loadingDeliveryFees = false;
        _deliveryFeesLoadFailed = true;
      });
    }
  }

  Future<bool> _ensureDeliveryFeeSelected() async {
    if (_loadingProfile || _loadingDeliveryFees) {
      _showMessage('Aguarde o cálculo da entrega pelo seu cadastro.');
      return false;
    }
    if (_deliveryFeesLoadFailed) {
      setState(() => _loadingDeliveryFees = true);
      await _loadDeliveryFees();
      if (!mounted) return false;
      if (_deliveryFeesLoadFailed) {
        _showMessage(
          'Não foi possível calcular a entrega. Tente novamente.',
          error: true,
        );
        return false;
      }
    }
    if (!_hasAddress) {
      await _openCustomerProfile();
      return false;
    }
    if (_deliveryFeeSelected) return true;
    _showMessage(
      'O restaurante não atende o bairro do seu cadastro. '
      'Confira seu endereço no perfil ou escolha outro restaurante.',
      error: true,
    );
    return false;
  }

  Future<void> _loadCustomerProfile() async {
    try {
      final user = await _ensureUser();

      if (user == null) {
        if (!mounted) return;

        setState(() {
          _loadingProfile = false;
        });

        return;
      }

      final document = await FirebaseFirestore.instance
          .collection('customer_profiles')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 12));

      final data = document.data();

      if (data == null) {
        if (!mounted) return;

        setState(() {
          _customerName = null;
          _customerPhone = null;
          _addressData = null;
          _deliveryAddress = null;
          _addressFromProfile = false;
          _profileComplete = false;
          _loadingProfile = false;
        });

        return;
      }

      final addressValue = data['address'];

      final address = addressValue is Map
          ? Map<String, dynamic>.from(addressValue)
          : <String, dynamic>{};

      final loadedAddress = _AddressData(
        street: address['street']?.toString() ?? '',
        number: address['number']?.toString() ?? '',
        neighborhood: address['neighborhood']?.toString() ?? '',
        complement: address['complement']?.toString() ?? '',
      );

      if (!mounted) return;

      final loadedName = data['name']?.toString().trim() ?? '';
      final loadedPhone = data['phone']?.toString().trim() ?? '';
      final phoneDigits = loadedPhone.replaceAll(RegExp(r'\D'), '');

      final profileComplete =
          validateCustomerEmail(data['email']?.toString()) == null &&
          loadedName.isNotEmpty &&
          (phoneDigits.length == 10 || phoneDigits.length == 11) &&
          loadedAddress.isValid;

      setState(() {
        _pendingPixOrder = null;
        _selectedDeliveryFee = null;
        _selectedDeliveryNeighborhood = null;
        _customerName = loadedName;
        _customerPhone = loadedPhone;
        _profileComplete = profileComplete;
        _loadingProfile = false;

        if (loadedAddress.isValid) {
          _addressData = loadedAddress;
          _deliveryAddress = loadedAddress.fullAddress;
          _addressFromProfile = true;
        } else {
          _addressData = null;
          _deliveryAddress = null;
          _addressFromProfile = false;
        }
      });

      if (mounted) {
        _syncDeliveryFeeWithNeighborhood(loadedAddress.neighborhood);
      }
    } catch (error, stackTrace) {
      debugPrint('Erro ao carregar perfil: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _loadingProfile = false;
      });
    }
  }

  Future<void> _openCustomerProfile() async {
    if (!_canEditCheckout()) return;
    if (_loadingProfile || _confirmingOrder || _pixFlowActive) {
      return;
    }

    final profileSaved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) {
          return const ProfileScreen(returnAfterSave: true);
        },
      ),
    );

    if (!mounted || profileSaved != true) {
      return;
    }

    setState(() {
      _loadingProfile = true;
    });

    await _loadCustomerProfile();

    if (!mounted) {
      return;
    }

    if (_profileComplete) {
      _showMessage('Dados do cliente atualizados.');
    }
  }

  bool _canEditCheckout() {
    if (_pendingMercadoPagoOrder != null) {
      _showMessage(
        'Retome o pagamento ou cancele pela tela de pagamento antes de alterar este pedido.',
      );
      return false;
    }
    if (_pendingDeliveryOrder == null) return true;
    _showMessage(
      'Este pedido já começou a ser enviado. Toque em Verificar envio '
      'para consultar a mesma tentativa, sem criar outro pedido.',
    );
    return false;
  }

  bool get _isOnlinePayment =>
      _paymentMethod == 'Mercado Pago' || _paymentMethod == 'Mercado Pago Pix';

  String get _primaryCheckoutActionLabel {
    if (_pendingMercadoPagoOrder != null) return 'Retomar pagamento';
    if (_pendingDeliveryOrder != null) return 'Verificar envio do pedido';
    if (_loadingProfile) {
      return 'Carregando seus dados...';
    }

    if (!_profileComplete) {
      return 'Informar dados do cliente';
    }

    if (!_hasAddress) {
      return 'Adicionar endereço';
    }

    if (!_deliveryFeeSelected) {
      if (_loadingDeliveryFees) return 'Calculando entrega...';
      if (_deliveryFeesLoadFailed) return 'Tentar calcular entrega novamente';
      return 'Bairro fora da área de entrega';
    }

    if (!_hasPayment) {
      return 'Escolher pagamento';
    }

    if (_paymentMethod == 'Mercado Pago Pix') return 'Gerar Pix';
    if (_paymentMethod == 'Mercado Pago') return 'Pagar com cartão';
    if (_paymentMethod == 'Mercado Pago (teste)') {
      return 'Simular pagamento';
    }
    if (_paymentMethod == 'InfinitePay') {
      return 'Pagar pela InfinitePay';
    }
    if (_paymentMethod == 'Pix') {
      return 'Ir para pagamento Pix';
    }

    return 'Confirmar pedido';
  }

  IconData get _primaryCheckoutActionIcon {
    if (!_profileComplete) {
      return Icons.person_add_alt_1_rounded;
    }

    if (!_hasAddress) {
      return Icons.location_on_outlined;
    }

    if (!_deliveryFeeSelected) {
      return Icons.delivery_dining_rounded;
    }

    if (!_hasPayment) {
      return Icons.account_balance_wallet_outlined;
    }

    if (_paymentMethod == 'InfinitePay') {
      return Icons.credit_card_rounded;
    }
    if (_paymentMethod == 'Pix') {
      return Icons.pix_rounded;
    }

    return Icons.send_rounded;
  }

  Future<void> _handlePrimaryCheckoutAction() async {
    if (_confirmingOrder || _pixFlowActive || _loadingProfile) {
      return;
    }

    if (_pendingDeliveryOrder != null) {
      await _confirmOrder();
      return;
    }

    if (!_profileComplete) {
      await _openCustomerProfile();
      return;
    }

    if (!_hasAddress) {
      await _openAddressForm();
      return;
    }

    if (!_deliveryFeeSelected) {
      await _ensureDeliveryFeeSelected();
      return;
    }

    if (!_hasPayment) {
      await _openPaymentMethods();
      return;
    }

    await _confirmOrder();
  }

  Future<bool> _requireCompleteProfile() async {
    if (_profileComplete) {
      return true;
    }

    _showMessage(
      'Complete seu perfil para continuar com o pedido.',
      error: true,
    );

    final profileSaved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) {
          return const ProfileScreen(returnAfterSave: true);
        },
      ),
    );

    if (!mounted) {
      return false;
    }

    if (profileSaved != true) {
      _showMessage(
        'É necessário completar o perfil antes de fazer o pedido.',
        error: true,
      );

      return false;
    }

    setState(() {
      _loadingProfile = true;
    });

    await _loadCustomerProfile();

    if (!mounted) {
      return false;
    }

    if (!_profileComplete) {
      _showMessage(
        'O perfil ainda está incompleto. Confira os dados informados.',
        error: true,
      );

      return false;
    }

    _showMessage('Perfil completo. Agora você pode confirmar o pedido.');

    return true;
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                error
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                color: Colors.white,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          backgroundColor: error ? const Color(0xFFB42318) : _successColor,
          behavior: SnackBarBehavior.fixed,
          duration: const Duration(seconds: 5),
        ),
      );
  }

  Future<void> _openAddressForm() async {
    await _openCustomerProfile();
  }

  Future<void> _openPaymentMethods() async {
    if (!_canEditCheckout()) return;
    if (_confirmingOrder || _pixFlowActive) {
      return;
    }

    // A aprovação pode mudar enquanto o cliente mantém o cardápio aberto.
    // Atualizar ANTES da lista, sem permitir cobrança se a consulta falhar.
    await _loadInfinitePayAvailability();
    final mercadoPagoMode = await MercadoPagoCheckoutService.availableMode(
      widget.restaurantId,
    );
    if (!mounted) return;

    final previousMethod = _paymentMethod;

    final selectedMethod = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return PaymentMethodSheet(
          mercadoPagoTestAvailable: mercadoPagoMode == 'test',
          mercadoPagoAvailable: mercadoPagoMode == 'production',
          infinitePayVisible: _infinitePayWorkerUrl.isNotEmpty,
          selectedMethod: _paymentMethod,
          infinitePayEnabled: _infinitePayEnabled,
          infinitePayMessage: _infinitePayAvailabilityMessage,
        );
      },
    );

    if (selectedMethod == null || !mounted) {
      return;
    }

    setState(() {
      _paymentMethod = selectedMethod;

      if (previousMethod != selectedMethod) {
        _pendingPixOrder = null;
      }
    });

    // No Pix, um único toque na opção já inicia o fluxo completo.
    // Não fazemos uma chamada recursiva para _confirmOrder, evitando que o
    // usuário precise selecionar Pix novamente.
    if (_isOnlinePayment && mounted) {
      await _startMercadoPagoProduction();
      return;
    }
    if (selectedMethod == 'Mercado Pago (teste)' && mounted) {
      await _startMercadoPagoTest();
      return;
    }
    if (selectedMethod == 'InfinitePay' && mounted) {
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      await _startInfinitePayFlow();
      return;
    }
    if (selectedMethod == 'Pix' && mounted) {
      await Future<void>.delayed(Duration.zero);

      if (!mounted) return;

      await _startPixFlow();
    }
  }

  void _applyCoupon() {
    if (!_canEditCheckout()) return;
    final coupon = _couponController.text.trim().toUpperCase();

    if (coupon == 'FLORIPA10') {
      var calculatedDiscount = widget.subtotal * 0.10;

      if (calculatedDiscount > 10) {
        calculatedDiscount = 10;
      }

      setState(() {
        _discount = calculatedDiscount;
        _couponApplied = true;
        _pendingPixOrder = null;
      });

      _showMessage('Cupom aplicado com sucesso!');

      return;
    }

    setState(() {
      _discount = 0;
      _couponApplied = false;
      _pendingPixOrder = null;
    });

    _showMessage(
      coupon.isEmpty ? 'Digite um cupom.' : 'Esse cupom não é válido.',
      error: true,
    );
  }

  OrderRecord _createPendingPixOrder({String paymentMethod = 'Pix'}) {
    final existingOrder = _pendingPixOrder;

    if (existingOrder != null && existingOrder.paymentMethod == paymentMethod) {
      return existingOrder;
    }

    final now = DateTime.now();
    final orderNumber =
        '#${FirebaseFirestore.instance.collection('pedidos').doc().id}';

    final order = OrderRecord(
      id: orderNumber,
      restaurantName: widget.restaurantName,
      total: _total,
      paymentMethod: paymentMethod,
      deliveryAddress: _deliveryAddress!,
      createdAt: now,
      status: OrderStatus.awaitingPayment,
    );

    _pendingPixOrder = order;
    return order;
  }

  Future<OrderRecord> _registerOrder() async {
    // Keep awaiting the same write after a timeout; do not start a second order.
    final submission = _orderSubmission ??= _saveDeliveryOrder();
    try {
      return await submission.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      rethrow;
    } catch (_) {
      _orderSubmission = null;
      rethrow;
    }
  }

  Future<OrderRecord> _saveDeliveryOrder() async {
    if (_registeredOrder != null) {
      return _registeredOrder!;
    }

    final now = DateTime.now();

    final orderNumber =
        '#${FirebaseFirestore.instance.collection('pedidos').doc().id}';

    final order = _pendingDeliveryOrder ??= OrderRecord(
      id: orderNumber,
      restaurantName: widget.restaurantName,
      total: _total,
      paymentMethod: _paymentMethod!,
      deliveryAddress: _deliveryAddress!,
      createdAt: now,
      status: _paymentMethod == 'Pix'
          ? OrderStatus.awaitingPayment
          : OrderStatus.awaitingConfirmation,
    );

    // Capture the request once so retries cannot mix an old total with
    // newly edited delivery or discount fields.
    final deliveryFee = _effectiveDeliveryFee;
    final discount = _discount;
    final description = _deliveryDescriptionController.text.trim();
    _persistDeliveryOrder ??= () => FirebaseOrderService.createOrder(
      orderId: order.id,
      restaurantId: widget.restaurantId,
      restaurantName: order.restaurantName,
      items: widget.items,
      itemCount: widget.itemCount,
      subtotal: widget.subtotal,
      deliveryFee: deliveryFee,
      discount: discount,
      total: order.total,
      paymentMethod: order.paymentMethod,
      deliveryAddress: order.deliveryAddress,
      deliveryDescription: description,
      createdAt: order.createdAt,
    );
    await _persistDeliveryOrder!();

    // Firebase is authoritative. Local history must not block completion.
    _registeredOrder = order;
    try {
      await OrderStore.addOrder(order);
    } catch (error, stackTrace) {
      debugPrint('Erro ao salvar histórico local: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    return order;
  }

  Future<OrderRecord> _reserveInfinitePayOrder() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Cliente sem autenticação.');
    final preferences = await SharedPreferences.getInstance();
    final signature = jsonEncode({
      'restaurantId': widget.restaurantId,
      'address': _deliveryAddress,
      'description': _deliveryDescriptionController.text.trim(),
      'total': _total,
      'items': widget.items
          .map(
            (item) => {
              'productId': item.produto.id,
              'quantity': item.quantidade,
              'unitPrice': item.valorUnitario,
              'observation': item.observacao,
              'extras':
                  item.adicionaisSelecionados.map((extra) => extra.id).toList()
                    ..sort(),
            },
          )
          .toList(),
    });
    final identity = await PendingInfinitePayOrderStore(preferences).reserve(
      uid: user.uid,
      restaurantId: widget.restaurantId,
      cartSignature: signature,
      createOrderId: () =>
          FirebaseFirestore.instance.collection('pedidos').doc().id,
      now: DateTime.now(),
      checkServer: (id) async {
        final doc = await FirebaseFirestore.instance
            .collection('pedidos')
            .doc(id)
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 15));
        if (!doc.exists) return PendingInfinitePayState.missing;
        final data = doc.data()!;
        if (data['customerId'] != user.uid ||
            data['restaurantId'] != widget.restaurantId ||
            data['paymentMethod'] != 'InfinitePay') {
          throw StateError(
            'Não foi possível conferir a tentativa anterior. Consulte seus pedidos.',
          );
        }
        return data['status'] == 'Aguardando pagamento' &&
                data['paymentStatus'] == 'Aguardando pagamento'
            ? PendingInfinitePayState.pending
            : PendingInfinitePayState.completed;
      },
    );
    final order = OrderRecord(
      id: '#${identity.orderId}',
      restaurantName: widget.restaurantName,
      total: _total,
      paymentMethod: 'InfinitePay',
      deliveryAddress: _deliveryAddress!,
      createdAt: identity.createdAt,
      status: OrderStatus.awaitingPayment,
    );
    _pendingPixOrder = order;
    return order;
  }

  Future<void> _startMercadoPagoProduction() async {
    if (!mounted ||
        _confirmingOrder ||
        _pixFlowActive ||
        !MercadoPagoCheckoutService.enabled) {
      return;
    }
    if (_discount > 0) {
      _showMessage(
        'Remova o cupom ou escolha outra forma de pagamento.',
        error: true,
      );
      return;
    }
    if (!await _requireCompleteProfile() ||
        !mounted ||
        !await _ensureDeliveryFeeSelected() ||
        !mounted) {
      return;
    }
    setState(() => _confirmingOrder = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw StateError('Cliente sem autenticação.');
      final preferences = await SharedPreferences.getInstance();
      final signature = jsonEncode({
        'restaurantId': widget.restaurantId,
        'total': _total,
        'address': _deliveryAddress,
        'description': _deliveryDescriptionController.text.trim(),
        'items': widget.items
            .map(
              (item) => {
                'id': item.produto.id,
                'quantity': item.quantidade,
                'price': item.valorUnitario,
                'observation': item.observacao,
                'extras':
                    item.adicionaisSelecionados
                        .map((extra) => extra.id)
                        .toList()
                      ..sort(),
              },
            )
            .toList(),
      });
      final identity = await PendingInfinitePayOrderStore(preferences).reserve(
        uid: user.uid,
        restaurantId: widget.restaurantId,
        cartSignature: signature,
        namespace: 'mercadopago_live',
        now: DateTime.now(),
        createOrderId: () =>
            FirebaseFirestore.instance.collection('pedidos').doc().id,
        checkServer: (id) async {
          final doc = await FirebaseFirestore.instance
              .collection('pedidos')
              .doc(id)
              .get(const GetOptions(source: Source.server));
          if (!doc.exists) return PendingInfinitePayState.missing;
          final data = doc.data()!;
          if (data['customerId'] != user.uid ||
              data['restaurantId'] != widget.restaurantId ||
              data['paymentMethod'] != 'Mercado Pago') {
            throw StateError('Não foi possível conferir o pagamento anterior.');
          }
          if (data['status'] == 'Cancelado') {
            return PendingInfinitePayState.completed;
          }
          // Reopen paid/rejected/pending orders, never silently create a second charge.
          return PendingInfinitePayState.pending;
        },
      );
      final order = OrderRecord(
        id: '#${identity.orderId}',
        restaurantName: widget.restaurantName,
        total: _total,
        paymentMethod: 'Mercado Pago',
        deliveryAddress: _deliveryAddress!,
        createdAt: identity.createdAt,
        status: OrderStatus.awaitingPayment,
      );
      _pendingMercadoPagoOrder = order;
      await FirebaseOrderService.createOrder(
        orderId: order.id,
        restaurantId: widget.restaurantId,
        restaurantName: widget.restaurantName,
        items: widget.items,
        itemCount: widget.itemCount,
        subtotal: widget.subtotal,
        deliveryFee: _effectiveDeliveryFee,
        discount: 0,
        total: _total,
        paymentMethod: 'Mercado Pago',
        deliveryAddress: order.deliveryAddress,
        deliveryDescription: _deliveryDescriptionController.text.trim(),
        createdAt: order.createdAt,
      );
      try {
        await OrderStore.addOrder(order);
      } catch (_) {
        // The server order and its recovery ID are already saved.
      }
      if (!mounted) return;
      // Leave this checkout route once an online order exists. Returning to the
      // menu must not convert this pending charge into another payment method.
      final track = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => MercadoPagoPaymentScreen(
            orderId: identity.orderId,
            initialPaymentMethod: _paymentMethod == 'Mercado Pago Pix'
                ? 'pix'
                : 'card',
          ),
        ),
      );
      if (!mounted) return;
      if (track == false) {
        setState(() {
          _paymentMethod = null;
          _pendingMercadoPagoOrder = null;
        });
        return;
      }
      _openOrderTracking(order);
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Não foi possível abrir o pagamento. Confira seus pedidos antes de tentar novamente.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _confirmingOrder = false);
    }
  }

  Future<void> _startMercadoPagoTest() async {
    if (!mounted ||
        _confirmingOrder ||
        _pixFlowActive ||
        !MercadoPagoCheckoutService.testEnabled) {
      return;
    }
    if (_discount > 0) {
      _showMessage('Remova o cupom para simular este pagamento.', error: true);
      return;
    }
    if (!await _requireCompleteProfile() ||
        !mounted ||
        !await _ensureDeliveryFeeSelected() ||
        !mounted) {
      return;
    }
    setState(() => _confirmingOrder = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw StateError('Cliente sem autenticação.');
      final preferences = await SharedPreferences.getInstance();
      final signature = jsonEncode({
        'restaurantId': widget.restaurantId,
        'total': _total,
        'address': _deliveryAddress,
        'items': widget.items
            .map(
              (item) => {
                'id': item.produto.id,
                'quantity': item.quantidade,
                'unitPrice': item.valorUnitario,
                'extras':
                    item.adicionaisSelecionados
                        .map((extra) => extra.id)
                        .toList()
                      ..sort(),
              },
            )
            .toList(),
      });
      final identity = await PendingInfinitePayOrderStore(preferences).reserve(
        uid: user.uid,
        restaurantId: widget.restaurantId,
        cartSignature: signature,
        namespace: 'mercadopago_test',
        now: DateTime.now(),
        createOrderId: () => FirebaseFirestore.instance
            .collection('mercadopago_test_orders')
            .doc()
            .id,
        checkServer: (id) async {
          final doc = await FirebaseFirestore.instance
              .collection('mercadopago_test_orders')
              .doc(id)
              .get(const GetOptions(source: Source.server));
          if (!doc.exists) return PendingInfinitePayState.missing;
          if (doc.data()?['customerId'] != user.uid) {
            throw StateError('Simulação não identificada.');
          }
          return (doc.data()?['status'] == 'Simulação aprovada' ||
                  doc.data()?['paymentStatus'] == 'Recusado (teste)')
              ? PendingInfinitePayState.completed
              : PendingInfinitePayState.pending;
        },
      );
      await FirebaseOrderService.createMercadoPagoTestOrder(
        orderId: identity.orderId,
        restaurantId: widget.restaurantId,
        items: widget.items,
        itemCount: widget.itemCount,
        subtotal: widget.subtotal,
        deliveryFee: _effectiveDeliveryFee,
        total: _total,
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => MercadoPagoTestScreen(orderId: identity.orderId),
        ),
      );
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Não foi possível abrir a simulação. Tente novamente no mesmo carrinho.',
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _confirmingOrder = false;
          _paymentMethod = null;
        });
      }
    }
  }

  Future<void> _startInfinitePayFlow() async {
    if (!mounted ||
        _confirmingOrder ||
        _pixFlowActive ||
        !_infinitePayEnabled ||
        _infinitePayWorkerUrl.isEmpty) {
      return;
    }

    // No Worker, o carrinho ainda nao aceita descontos: nao criar pedido
    // nem link com valor diferente do catalogo validado no servidor.
    if (_discount > 0) {
      _showMessage(
        'Cupom nao esta disponivel para pagamento pela InfinitePay. '
        'Remova o cupom ou escolha outra forma de pagamento.',
        error: true,
      );
      return;
    }

    if (!await _requireCompleteProfile() || !mounted) {
      return;
    }
    if (!_hasAddress || !await _ensureDeliveryFeeSelected() || !mounted) {
      return;
    }

    setState(() => _confirmingOrder = true);
    try {
      // Keep the same pending order on retries; never create a new checkout
      // from a price chosen by the browser.
      final order = await _reserveInfinitePayOrder();
      await FirebaseOrderService.createOrder(
        orderId: order.id,
        restaurantId: widget.restaurantId,
        restaurantName: order.restaurantName,
        items: widget.items,
        itemCount: widget.itemCount,
        subtotal: widget.subtotal,
        deliveryFee: _effectiveDeliveryFee,
        discount: _discount,
        total: order.total,
        paymentMethod: 'InfinitePay',
        deliveryAddress: order.deliveryAddress,
        deliveryDescription: _deliveryDescriptionController.text.trim(),
        createdAt: order.createdAt,
      );
      final checkout = await InfinitePayCheckoutService().createCheckout(
        orderId: order.id,
      );
      final opened = await launchUrl(checkout, webOnlyWindowName: '_self');
      if (!opened) {
        throw StateError('O navegador não abriu a InfinitePay.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Não foi possível iniciar o pagamento pela InfinitePay. '
          'O pedido não foi marcado como pago. Tente novamente. $error',
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _confirmingOrder = false);
      }
    }
  }

  Future<void> _startPixFlow() async {
    if (_confirmingOrder || _pixFlowActive || !mounted) {
      return;
    }

    if (_loadingProfile) {
      _showMessage('Aguarde o carregamento do perfil.', error: true);
      return;
    }

    final profileReady = await _requireCompleteProfile();

    if (!profileReady || !mounted) {
      return;
    }

    if (!_hasAddress) {
      _showMessage('Adicione o endereço de entrega.', error: true);
      await _openAddressForm();

      if (!mounted || !_hasAddress) {
        return;
      }
    }

    final deliveryFeeReady = await _ensureDeliveryFeeSelected();

    if (!deliveryFeeReady || !mounted) {
      return;
    }

    final pendingOrder = _createPendingPixOrder();
    await _openPixPaymentScreen(pendingOrder);
  }

  Future<void> _confirmOrder() async {
    if (_confirmingOrder || _pixFlowActive) {
      return;
    }

    if (_pendingMercadoPagoOrder != null) {
      await _startMercadoPagoProduction();
      return;
    }

    if (_pendingDeliveryOrder == null) {
      if (_loadingProfile) {
        _showMessage('Aguarde o carregamento do perfil.', error: true);
        return;
      }

      final profileReady = await _requireCompleteProfile();

      if (!profileReady || !mounted) {
        return;
      }

      if (!_hasAddress) {
        _showMessage('Adicione o endereço de entrega.', error: true);
        await _openAddressForm();
        return;
      }

      final deliveryFeeReady = await _ensureDeliveryFeeSelected();

      if (!deliveryFeeReady || !mounted) {
        return;
      }

      if (!_hasPayment) {
        _showMessage('Escolha uma forma de pagamento.', error: true);
        await _openPaymentMethods();
        return;
      }

      if (_isOnlinePayment) {
        await _startMercadoPagoProduction();
        return;
      }
      if (_paymentMethod == 'Mercado Pago (teste)') {
        await _startMercadoPagoTest();
        return;
      }
      if (_paymentMethod == 'InfinitePay') {
        await _startInfinitePayFlow();
        return;
      }
      if (_paymentMethod == 'Pix') {
        await _startPixFlow();
        return;
      }
    }

    setState(() {
      _confirmingOrder = true;
    });

    OrderRecord? registeredOrder;

    try {
      registeredOrder = await _registerOrder();
    } on TimeoutException catch (error, stackTrace) {
      debugPrint('Tempo esgotado ao registrar pedido: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showMessage(
        'O envio demorou mais que o esperado. '
        'Verifique sua internet e tente novamente.',
        error: true,
      );
    } on FirebaseException catch (error, stackTrace) {
      debugPrint(
        'Erro do Firebase: '
        '${error.code} - ${error.message}',
      );
      debugPrintStack(stackTrace: stackTrace);

      String message;

      switch (error.code) {
        case 'permission-denied':
          message =
              'O pedido foi bloqueado pelas regras '
              'do Firebase. Código: permission-denied.';
          break;

        case 'unauthenticated':
          message =
              'Não foi possível identificar o cliente. '
              'Tente novamente.';
          break;

        case 'network-request-failed':
        case 'unavailable':
          message =
              'Sem conexão com o Firebase. '
              'Verifique sua internet.';
          break;

        default:
          message =
              'Não foi possível registrar o pedido. '
              'Código: ${error.code}.';
      }

      _showMessage(message, error: true);
    } catch (error, stackTrace) {
      debugPrint('Erro ao registrar pedido: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showMessage(
        'Não foi possível registrar o pedido. '
        'Tente novamente.',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _confirmingOrder = false;
        });
      }
    }

    if (registeredOrder == null || !mounted) {
      return;
    }

    _openOrderTracking(registeredOrder);
  }

  Future<void> _openPixPaymentScreen(OrderRecord order) async {
    if (_pixFlowActive || !mounted) {
      return;
    }

    setState(() {
      _pixFlowActive = true;
    });

    bool paymentReported = false;

    try {
      paymentReported =
          await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (context) {
                return PixPaymentScreen(
                  orderId: order.id,
                  restaurantId: widget.restaurantId,
                  restaurantName: order.restaurantName,
                  items: widget.items,
                  itemCount: widget.itemCount,
                  subtotal: widget.subtotal,
                  deliveryFee: _effectiveDeliveryFee,
                  discount: _discount,
                  total: order.total,
                  deliveryAddress: _pixDeliveryAddress,
                  createdAt: order.createdAt,
                );
              },
            ),
          ) ??
          false;
    } finally {
      if (mounted) {
        setState(() {
          _pixFlowActive = false;
        });
      }
    }

    if (!mounted || !paymentReported) {
      return;
    }

    final confirmedOrder = order.copyWith(
      status: OrderStatus.awaitingPixConfirmation,
    );

    try {
      await OrderStore.addOrder(confirmedOrder);
    } catch (error, stackTrace) {
      // O pedido já foi salvo no Firebase. Uma falha no histórico local não
      // deve impedir a abertura do acompanhamento.
      debugPrint('Erro ao salvar pedido Pix localmente: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    _registeredOrder = confirmedOrder;
    _pendingPixOrder = null;

    if (!mounted) return;

    _openOrderTracking(confirmedOrder);
  }

  void _goBackToMenu() {
    if (_confirmingOrder) {
      return;
    }

    Navigator.maybePop(context);
  }

  Future<void> _cancelOrder() async {
    if (_pendingMercadoPagoOrder != null) {
      _showMessage(
        'Cancele pela tela de pagamento para conferir se já houve cobrança.',
      );
      await _startMercadoPagoProduction();
      return;
    }
    if (!_canEditCheckout()) return;
    if (_confirmingOrder) {
      return;
    }

    final shouldCancel = await showDialog<bool>(
      context: context,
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
              color: Color(0xFFFFECEA),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFB42318),
              size: 36,
            ),
          ),
          title: const Text(
            'Cancelar pedido?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _primaryColor,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: const Text(
            'Os produtos adicionados serão removidos do carrinho. '
            'Essa ação não poderá ser desfeita.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _mutedColor, fontSize: 14, height: 1.4),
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
                      side: const BorderSide(color: _borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Voltar',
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
                      backgroundColor: const Color(0xFFB42318),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Sim, cancelar',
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

    if (!mounted || shouldCancel != true) {
      return;
    }

    Navigator.pop(context, CheckoutResult.canceled);
  }

  IconData get _paymentIcon {
    switch (_paymentMethod) {
      case 'Pix':
      case 'Mercado Pago Pix':
        return Icons.pix_rounded;

      case 'Mercado Pago':
      case 'Cartão de crédito':
        return Icons.credit_card_rounded;

      case 'Dinheiro':
        return Icons.payments_outlined;

      default:
        return Icons.account_balance_wallet_outlined;
    }
  }

  String get _deliveryTitle {
    final name = _customerName?.trim() ?? '';

    if (!_hasAddress) {
      return 'Adicionar endereço';
    }

    if (name.isNotEmpty) {
      return 'Entregar para $name';
    }

    return 'Entregar em';
  }

  String get _deliverySubtitle {
    if (_loadingProfile) {
      return 'Buscando endereço salvo...';
    }

    if (!_hasAddress) {
      return 'Informe onde deseja receber o pedido';
    }

    final phone = _customerPhone?.trim() ?? '';

    if (phone.isEmpty) {
      return _deliveryAddress!;
    }

    return '${_deliveryAddress!}\n${_formatPhone(phone)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _primaryColor,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Finalizar pedido',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 220),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildProgressCard(),
                const SizedBox(height: 24),
                _buildSectionTitle(
                  title: 'Seu pedido',
                  icon: Icons.shopping_bag_outlined,
                ),
                const SizedBox(height: 11),
                _buildOrderItemsCard(),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Dados do cliente',
                  icon: Icons.person_outline_rounded,
                ),
                const SizedBox(height: 11),
                _buildCustomerCard(),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Endereço de entrega',
                  icon: Icons.location_on_outlined,
                ),
                const SizedBox(height: 11),
                _buildDeliveryCard(),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Taxa de entrega',
                  icon: Icons.delivery_dining_outlined,
                ),
                const SizedBox(height: 11),
                _buildDeliveryFeeCard(),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Descrição da entrega',
                  icon: Icons.delivery_dining_outlined,
                ),
                const SizedBox(height: 11),
                _buildDeliveryDescriptionCard(),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Pagamento',
                  icon: Icons.account_balance_wallet_outlined,
                ),
                const SizedBox(height: 11),
                _buildActionCard(
                  icon: _paymentIcon,
                  title: _paymentMethod == 'Mercado Pago Pix'
                      ? 'Pix online'
                      : _paymentMethod == 'Mercado Pago'
                      ? 'Cartão online'
                      : _paymentMethod == 'Cartão de crédito'
                      ? 'Cartão na entrega'
                      : _paymentMethod == 'Dinheiro'
                      ? 'Dinheiro na entrega'
                      : _paymentMethod ?? 'Escolher pagamento',
                  subtitle: _hasPayment
                      ? 'Toque para alterar'
                      : 'Pix, cartão ou dinheiro',
                  completed: _hasPayment,
                  onTap: _openPaymentMethods,
                ),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Cupom de desconto',
                  icon: Icons.local_offer_outlined,
                ),
                const SizedBox(height: 11),
                _buildCouponCard(),
                const SizedBox(height: 25),
                _buildSectionTitle(
                  title: 'Valores',
                  icon: Icons.receipt_long_outlined,
                ),
                const SizedBox(height: 11),
                _buildValuesCard(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _pixFlowActive ? null : _buildBottomBar(),
    );
  }

  Widget _buildProgressCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        children: [
          _buildProgressItem(
            icon: Icons.shopping_bag_rounded,
            label: 'Pedido',
            completed: true,
          ),
          _buildProgressLine(completed: _profileComplete),
          _buildProgressItem(
            icon: Icons.person_rounded,
            label: 'Cliente',
            completed: _profileComplete,
          ),
          _buildProgressLine(completed: _hasAddress),
          _buildProgressItem(
            icon: Icons.location_on_rounded,
            label: 'Entrega',
            completed: _hasAddress,
          ),
          _buildProgressLine(completed: _hasPayment),
          _buildProgressItem(
            icon: Icons.account_balance_wallet_rounded,
            label: 'Pagamento',
            completed: _hasPayment,
          ),
        ],
      ),
    );
  }

  Widget _buildProgressItem({
    required IconData icon,
    required String label,
    required bool completed,
  }) {
    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: completed ? _accentColor : const Color(0xFFE9EDF0),
            shape: BoxShape.circle,
          ),
          child: Icon(
            completed ? Icons.check_rounded : icon,
            color: completed ? Colors.white : _mutedColor,
            size: 20,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            color: completed ? _primaryColor : _mutedColor,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressLine({required bool completed}) {
    return Expanded(
      child: Container(
        height: 3,
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 20),
        decoration: BoxDecoration(
          color: completed ? _accentColor : const Color(0xFFE5E9EC),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  Widget _buildOrderItemsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: _borderColor),
        boxShadow: [
          BoxShadow(
            color: _primaryColor.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.restaurantName,
                  style: const TextStyle(
                    color: _primaryColor,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${widget.itemCount} '
                  '${widget.itemCount == 1 ? 'item' : 'itens'}',
                  style: const TextStyle(
                    color: _accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          if (widget.items.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 15),
              child: Divider(height: 1),
            ),
            ...List.generate(widget.items.length, (index) {
              final item = widget.items[index];

              return Column(
                children: [
                  _buildOrderItem(item),
                  if (index != widget.items.length - 1)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(height: 1),
                    ),
                ],
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderItem(ItemCarrinho item) {
    final grouped = _groupedSelections(item);
    final extras = _legacyExtras(item);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _primaryColor,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Text(
            '${item.quantidade}x',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.produto.nome,
                style: const TextStyle(
                  color: _textColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (grouped.isNotEmpty) ...[
                const SizedBox(height: 5),
                ...grouped.entries.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${entry.key}: ${entry.value.join(', ')}',
                      style: const TextStyle(
                        color: _accentColor,
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
              if (extras.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Extras: ${extras.join(', ')}',
                  style: const TextStyle(
                    color: _accentColor,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (item.observacao.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Observação: ${item.observacao}',
                  style: const TextStyle(
                    color: _mutedColor,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          _formatPrice(item.valorTotal),
          style: const TextStyle(
            color: _primaryColor,
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildCustomerCard() {
    if (_loadingProfile) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderColor),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 23,
              height: 23,
              child: CircularProgressIndicator(
                color: _accentColor,
                strokeWidth: 2.5,
              ),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Carregando seus dados...',
                style: TextStyle(
                  color: _mutedColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final name = _customerName?.trim() ?? '';
    final phone = _customerPhone?.trim() ?? '';

    return _buildActionCard(
      icon: Icons.person_outline_rounded,
      title: _profileComplete && name.isNotEmpty ? name : 'Informe seus dados',
      subtitle: _profileComplete
          ? '${_formatPhone(phone)} • Toque para revisar'
          : 'Nome, WhatsApp e e-mail para concluir seu pedido',
      completed: _profileComplete,
      onTap: _openCustomerProfile,
    );
  }

  Widget _buildDeliveryCard() {
    if (_loadingProfile) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderColor),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 23,
              height: 23,
              child: CircularProgressIndicator(
                color: _accentColor,
                strokeWidth: 2.5,
              ),
            ),
            SizedBox(width: 14),
            Text(
              'Buscando endereço salvo...',
              style: TextStyle(color: _mutedColor, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildActionCard(
          icon: Icons.location_on_rounded,
          title: _deliveryTitle,
          subtitle: _deliverySubtitle,
          completed: _hasAddress,
          onTap: _openAddressForm,
        ),
        if (_addressFromProfile) ...[
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                color: _successColor,
                size: 17,
              ),
              SizedBox(width: 6),
              Text(
                'Endereço carregado do perfil',
                style: TextStyle(
                  color: _successColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildDeliveryFeeCard() {
    final calculating = _loadingProfile || _loadingDeliveryFees;
    final neighborhood = _addressData?.neighborhood.trim() ?? '';
    final String message;
    if (calculating) {
      message = 'Calculando automaticamente pelo endereço do cadastro...';
    } else if (_deliveryFeesLoadFailed) {
      message =
          'Não foi possível consultar a taxa. Tente novamente antes de confirmar.';
    } else if (!_hasAddress) {
      message =
          'Complete o endereço no seu perfil para calcular a entrega automaticamente.';
    } else if (!_deliveryFeeSelected) {
      message =
          'O restaurante não atende o bairro $neighborhood. '
          'Confira seu endereço no perfil ou escolha outro restaurante.';
    } else {
      message = _effectiveDeliveryFee == 0
          ? 'Entrega grátis para o endereço cadastrado.'
          : 'Calculada automaticamente para $neighborhood: '
                '${_formatPrice(_effectiveDeliveryFee)}.';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.delivery_dining_rounded, color: _accentColor),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }

  Widget _buildDeliveryDescriptionCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderColor),
      ),
      child: TextField(
        controller: _deliveryDescriptionController,
        enabled: !_confirmingOrder && !_pixFlowActive,
        minLines: 2,
        maxLines: 3,
        maxLength: 180,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText:
              'Ex.: entregar na portaria, casa dos fundos, portão azul...',
          helperText: 'Informação opcional para facilitar a entrega.',
          prefixIcon: const Icon(Icons.notes_rounded, color: _accentColor),
          filled: true,
          fillColor: _backgroundColor,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _accentColor, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildCouponCard() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: _couponApplied ? _successColor : _borderColor,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _couponController,
                  enabled: !_confirmingOrder,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (value) {
                    _applyCoupon();
                  },
                  decoration: const InputDecoration(
                    hintText: 'Digite seu cupom',
                    prefixIcon: Icon(
                      Icons.local_offer_outlined,
                      color: _accentColor,
                    ),
                    border: InputBorder.none,
                  ),
                ),
              ),
              FilledButton(
                onPressed: _confirmingOrder ? null : _applyCoupon,
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: const Text(
                  'Aplicar',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          if (_couponApplied)
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 8, 10, 2),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: _successColor,
                    size: 19,
                  ),
                  SizedBox(width: 7),
                  Text(
                    'Cupom FLORIPA10 aplicado',
                    style: TextStyle(
                      color: _successColor,
                      fontSize: 13,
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

  Widget _buildValuesCard() {
    final waitingForNeighborhood = !_deliveryFeeSelected;
    final deliveryFee = _effectiveDeliveryFee;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        children: [
          _buildPriceRow(
            label: 'Subtotal',
            value: _formatPrice(widget.subtotal),
          ),
          const SizedBox(height: 13),
          _buildPriceRow(
            label: 'Taxa de entrega',
            value: waitingForNeighborhood
                ? (_loadingProfile || _loadingDeliveryFees
                      ? 'Calculando...'
                      : 'Indisponível')
                : deliveryFee == 0
                ? 'Grátis'
                : _formatPrice(deliveryFee),
            valueColor: waitingForNeighborhood
                ? _accentColor
                : deliveryFee == 0
                ? _successColor
                : null,
          ),
          if (_discount > 0) ...[
            const SizedBox(height: 13),
            _buildPriceRow(
              label: 'Desconto',
              value: '- ${_formatPrice(_discount)}',
              valueColor: _successColor,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 17),
            child: Divider(height: 1),
          ),
          _buildPriceRow(
            label: 'Total',
            value: _deliveryFeeSelected ? _formatPrice(_total) : 'A calcular',
            highlighted: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle({required String title, required IconData icon}) {
    return Row(
      children: [
        Icon(icon, color: _accentColor, size: 22),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            color: _primaryColor,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool completed,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: _confirmingOrder ? null : onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: completed
                  ? _successColor.withValues(alpha: 0.45)
                  : _borderColor,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: completed
                      ? const Color(0xFFE7F6EC)
                      : _accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  completed ? Icons.check_rounded : icon,
                  color: completed ? _successColor : _accentColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _primaryColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _mutedColor,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF98A3AA)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPriceRow({
    required String label,
    required String value,
    bool highlighted = false,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            color: highlighted ? _primaryColor : _mutedColor,
            fontSize: highlighted ? 18 : 15,
            fontWeight: highlighted ? FontWeight.w900 : FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? (highlighted ? _accentColor : _primaryColor),
            fontSize: highlighted ? 20 : 15,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBar() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: _borderColor)),
          boxShadow: [
            BoxShadow(
              color: _primaryColor.withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: CheckoutFooterLayout(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      'Total do pedido',
                      style: TextStyle(
                        color: _mutedColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _deliveryFeeSelected
                          ? _formatPrice(_total)
                          : 'A calcular',
                      style: const TextStyle(
                        color: _primaryColor,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 55,
                        child: OutlinedButton.icon(
                          onPressed: _confirmingOrder ? null : _goBackToMenu,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _primaryColor,
                            side: const BorderSide(
                              color: _primaryColor,
                              width: 1.4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(17),
                            ),
                          ),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                          label: const Text(
                            'Pedir mais',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 55,
                        child: FilledButton(
                          onPressed:
                              _confirmingOrder ||
                                  _loadingProfile ||
                                  _pixFlowActive
                              ? null
                              : _handlePrimaryCheckoutAction,
                          style: FilledButton.styleFrom(
                            backgroundColor: _primaryColor,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: _primaryColor.withValues(
                              alpha: 0.62,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(17),
                            ),
                          ),
                          child: _confirmingOrder
                              ? const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 21,
                                      height: 21,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      'Enviando...',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        _primaryCheckoutActionLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Icon(_primaryCheckoutActionIcon, size: 21),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: TextButton.icon(
                    onPressed: _confirmingOrder ? null : _cancelOrder,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB42318),
                      disabledForegroundColor: const Color(
                        0xFFB42318,
                      ).withValues(alpha: 0.45),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    label: const Text(
                      'Cancelar pedido e limpar carrinho',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddressData {
  final String street;
  final String number;
  final String neighborhood;
  final String complement;

  const _AddressData({
    required this.street,
    required this.number,
    required this.neighborhood,
    required this.complement,
  });

  bool get isValid {
    return street.trim().isNotEmpty &&
        number.trim().isNotEmpty &&
        neighborhood.trim().isNotEmpty;
  }

  String get fullAddress {
    var address =
        '${street.trim()}, ${number.trim()} - '
        '${neighborhood.trim()}';

    if (complement.trim().isNotEmpty) {
      address += '\n${complement.trim()}';
    }

    return address;
  }
}
