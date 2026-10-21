import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/product.dart';
import '../../services/firebase_order_service.dart';
import '../orders/order_tracking_screen.dart';
import '../orders/orders_screen.dart';
import '../profile/profile_screen.dart';
import 'pix_payment_screen.dart';

const Color _primaryColor = Color(0xFF1C1C1C);
const Color _accentColor = Color(0xFFFFC400);
const Color _backgroundColor = Color(0xFFF7F7F7);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);
const Color _successColor = Color(0xFF218C4A);

enum CheckoutResult { canceled }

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
  String? _selectedDeliveryFeeKey;
  String? _selectedDeliveryNeighborhood;
  double? _selectedDeliveryFee;

  double _discount = 0;

  bool _loadingProfile = true;
  bool _loadingDeliveryFees = true;
  bool _deliveryFeesLoadFailed = false;
  bool _profileComplete = false;
  bool _addressFromProfile = false;
  bool _couponApplied = false;
  bool _confirmingOrder = false;
  bool _pixFlowActive = false;

  OrderRecord? _registeredOrder;
  OrderRecord? _pendingPixOrder;

  @override
  void initState() {
    super.initState();
    _loadDeliveryFees();
    _loadCustomerProfile();
    _loadRestaurantWhatsapp();
  }

  @override
  void dispose() {
    _couponController.dispose();
    _deliveryDescriptionController.dispose();
    super.dispose();
  }

  bool get _usesNeighborhoodDeliveryFees => _deliveryFees.isNotEmpty;

  bool get _deliveryFeeSelected {
    return !_usesNeighborhoodDeliveryFees || _selectedDeliveryFee != null;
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

  String? _normalizeWhatsappForBrazil(String? value) {
    if (value == null) {
      return null;
    }

    var digits = _onlyDigits(value);

    if (digits.isEmpty) {
      return null;
    }

    // Remove zeros usados como prefixo de discagem.
    digits = digits.replaceFirst(RegExp(r'^0+'), '');

    if ((digits.length == 10 || digits.length == 11) &&
        !digits.startsWith('55')) {
      digits = '55$digits';
    }

    if (digits.length < 12 || digits.length > 13) {
      return null;
    }

    return digits;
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
    return item.adicionaisSelecionados.where((addition) {
      return addition.nome.indexOf(': ') <= 0;
    }).map((addition) => addition.nome).toList();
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
    buffer.writeln(_paymentMethod ?? order.paymentMethod);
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

  Future<bool> _openRestaurantWhatsApp(OrderRecord order) async {
    var whatsapp = _normalizeWhatsappForBrazil(_restaurantWhatsapp);

    if (whatsapp == null) {
      final loadedWhatsapp = await _findRestaurantWhatsapp();
      _restaurantWhatsapp = loadedWhatsapp;
      whatsapp = _normalizeWhatsappForBrazil(loadedWhatsapp);
    }

    if (whatsapp == null) {
      _showMessage(
        'O restaurante ainda não cadastrou um WhatsApp válido.',
        error: true,
      );
      return false;
    }

    final uri = Uri.https(
      'wa.me',
      '/$whatsapp',
      <String, String>{'text': _buildWhatsAppMessage(order)},
    );

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );

      if (!opened) {
        _showMessage(
          'Não foi possível abrir o WhatsApp do restaurante.',
          error: true,
        );
      }

      return opened;
    } catch (error, stackTrace) {
      debugPrint('Erro ao abrir WhatsApp: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showMessage(
        'Não foi possível abrir o WhatsApp do restaurante.',
        error: true,
      );
      return false;
    }
  }

  void _openOrderTracking(OrderRecord order) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) {
          return OrderTrackingScreen(
            orderId: order.id,
            restaurantName: order.restaurantName,
            total: order.total,
            paymentMethod: order.paymentMethod,
            deliveryAddress: order.deliveryAddress,
            initialStatus: order.status,
            onAdvanceStatus: order.paymentMethod == 'Pix'
                ? null
                : () {
                    return OrderStore.advanceOrderStatus(order.id);
                  },
          );
        },
      ),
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

  double? _parseDeliveryFeeValue(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    if (value is String) {
      final normalized = value.trim().replaceAll(',', '.');
      return double.tryParse(normalized);
    }

    return null;
  }

  String _normalizeNeighborhood(String value) {
    var normalized = value.trim().toLowerCase();

    const replacements = <String, String>{
      'á': 'a',
      'à': 'a',
      'ã': 'a',
      'â': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'õ': 'o',
      'ô': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
    };

    replacements.forEach((from, to) {
      normalized = normalized.replaceAll(from, to);
    });

    normalized = normalized.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    normalized = normalized.replaceAll(RegExp(r'^-+|-+$'), '');

    return normalized;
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

  String? _findDeliveryFeeKeyForNeighborhood(String neighborhood) {
    final normalizedNeighborhood = _normalizeNeighborhood(neighborhood);

    if (normalizedNeighborhood.isEmpty) {
      return null;
    }

    for (final key in _deliveryFees.keys) {
      if (_normalizeNeighborhood(key) == normalizedNeighborhood) {
        return key;
      }
    }

    return null;
  }

  void _syncDeliveryFeeWithNeighborhood(String neighborhood) {
    if (!mounted || !_usesNeighborhoodDeliveryFees) {
      return;
    }

    final matchedKey = _findDeliveryFeeKeyForNeighborhood(neighborhood);

    setState(() {
      if (matchedKey == null) {
        _selectedDeliveryFeeKey = null;
        _selectedDeliveryNeighborhood = null;
        _selectedDeliveryFee = null;
      } else {
        _selectedDeliveryFeeKey = matchedKey;
        _selectedDeliveryNeighborhood = _deliveryNeighborhoodLabel(matchedKey);
        _selectedDeliveryFee = _deliveryFees[matchedKey];
      }

      _pendingPixOrder = null;
    });
  }

  void _selectDeliveryFeeKey(String key) {
    if (!mounted) {
      return;
    }

    final fee = _deliveryFees[key];

    if (fee == null) {
      return;
    }

    final neighborhoodLabel = _deliveryNeighborhoodLabel(key);

    setState(() {
      _selectedDeliveryFeeKey = key;
      _selectedDeliveryNeighborhood = neighborhoodLabel;
      _selectedDeliveryFee = fee;
      _pendingPixOrder = null;

      final currentAddress = _addressData;

      if (currentAddress != null &&
          _normalizeNeighborhood(currentAddress.neighborhood) !=
              _normalizeNeighborhood(neighborhoodLabel)) {
        final updatedAddress = currentAddress.copyWith(
          neighborhood: neighborhoodLabel,
        );

        _addressData = updatedAddress;
        _deliveryAddress = updatedAddress.fullAddress;
        _addressFromProfile = false;
      }
    });
  }

  Map<String, double> _extractDeliveryFees(Map<String, dynamic>? data) {
    final loadedFees = <String, double>{};
    final rawDeliveryFees = data?['deliveryFees'];

    if (rawDeliveryFees is Map) {
      for (final entry in rawDeliveryFees.entries) {
        final key = entry.key.toString().trim();
        final fee = _parseDeliveryFeeValue(entry.value);

        if (key.isNotEmpty && fee != null && fee >= 0) {
          loadedFees[key] = fee;
        }
      }
    }

    return loadedFees;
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

      final fees = _extractDeliveryFees(document.data());

      if (fees.isNotEmpty) {
        debugPrint(
          'Taxas de entrega carregadas pelo documento: '
          '$candidateId -> $fees',
        );
        return fees;
      }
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

      final fees = _extractDeliveryFees(document.data());

      if (fees.isNotEmpty) {
        debugPrint(
          'Taxas de entrega carregadas pelo restaurante encontrado: '
          '${document.id} -> $fees',
        );
        return fees;
      }
    }

    debugPrint(
      'Nenhum deliveryFees encontrado para '
      'restaurantId="${widget.restaurantId}" '
      'restaurantName="${widget.restaurantName}".',
    );

    return <String, double>{};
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
        _loadingDeliveryFees = false;
        _deliveryFeesLoadFailed = sortedFees.isEmpty;
      });

      final currentNeighborhood = _addressData?.neighborhood.trim() ?? '';

      if (currentNeighborhood.isNotEmpty && mounted) {
        _syncDeliveryFeeWithNeighborhood(currentNeighborhood);
      }
    } catch (error, stackTrace) {
      debugPrint('Erro ao carregar taxas por bairro: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      // Compatibilidade: se não for possível ler deliveryFees, o checkout
      // continua usando widget.deliveryFee como fazia antes.
      setState(() {
        _deliveryFees = <String, double>{};
        _loadingDeliveryFees = false;
        _deliveryFeesLoadFailed = true;
      });
    }
  }

  Future<void> _openDeliveryNeighborhoodPicker() async {
    if (_confirmingOrder || _pixFlowActive) {
      return;
    }

    if (_loadingDeliveryFees) {
      _showMessage(
        'Aguarde o carregamento das taxas de entrega.',
        error: true,
      );
      return;
    }

    if (_deliveryFees.isEmpty) {
      if (_deliveryFeesLoadFailed) {
        _showMessage(
          'Não foi possível carregar as taxas por bairro. '
          'A taxa padrão será utilizada.',
          error: true,
        );
      }

      return;
    }

    final selectedKey = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final entries = _deliveryFees.entries.toList();

        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(29),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      child: Column(
                        children: [
                          Container(
                            width: 45,
                            height: 5,
                            decoration: BoxDecoration(
                              color: const Color(0xFFD5DADF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          const SizedBox(height: 22),
                          const Row(
                            children: [
                              Icon(
                                Icons.delivery_dining_rounded,
                                color: _accentColor,
                                size: 27,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Escolha o bairro',
                                  style: TextStyle(
                                    color: _primaryColor,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'A taxa de entrega será calculada '
                              'automaticamente pelo bairro.',
                              style: TextStyle(
                                color: _mutedColor,
                                fontSize: 14,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final selected = entry.key == _selectedDeliveryFeeKey;
                          final label = _deliveryNeighborhoodLabel(entry.key);

                          return Material(
                            color: selected
                                ? const Color(0xFFE7F6EC)
                                : _backgroundColor,
                            borderRadius: BorderRadius.circular(17),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(17),
                              onTap: () {
                                Navigator.pop(sheetContext, entry.key);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(17),
                                  border: Border.all(
                                    color: selected
                                        ? _successColor.withValues(alpha: 0.45)
                                        : _borderColor,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 43,
                                      height: 43,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? Colors.white
                                            : _accentColor.withValues(
                                                alpha: 0.12,
                                              ),
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      child: Icon(
                                        selected
                                            ? Icons.check_rounded
                                            : Icons.location_on_outlined,
                                        color: selected
                                            ? _successColor
                                            : _accentColor,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        label,
                                        style: const TextStyle(
                                          color: _primaryColor,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      entry.value == 0
                                          ? 'Grátis'
                                          : _formatPrice(entry.value),
                                      style: TextStyle(
                                        color: entry.value == 0
                                            ? _successColor
                                            : _primaryColor,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    if (selectedKey == null || !mounted) {
      return;
    }

    _selectDeliveryFeeKey(selectedKey);
    _showMessage(
      'Taxa de entrega atualizada para '
      '${_deliveryNeighborhoodLabel(selectedKey)}.',
    );
  }

  Future<bool> _ensureDeliveryFeeSelected() async {
    if (_loadingDeliveryFees) {
      _showMessage(
        'Aguarde o carregamento das taxas de entrega.',
        error: true,
      );
      return false;
    }

    if (!_usesNeighborhoodDeliveryFees) {
      return true;
    }

    if (_selectedDeliveryFee != null) {
      return true;
    }

    _showMessage(
      'Escolha o bairro para calcular a taxa de entrega.',
      error: true,
    );

    await _openDeliveryNeighborhoodPicker();

    return mounted && _selectedDeliveryFee != null;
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
          loadedName.isNotEmpty &&
          (phoneDigits.length == 10 || phoneDigits.length == 11) &&
          loadedAddress.isValid;

      setState(() {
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

      if (loadedAddress.isValid && mounted) {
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

  String get _primaryCheckoutActionLabel {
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
      return 'Escolher bairro e taxa';
    }

    if (!_hasPayment) {
      return 'Escolher pagamento';
    }

    if (_paymentMethod == 'Pix') {
      return 'Ir para pagamento Pix';
    }

    return 'Confirmar e enviar no WhatsApp';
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

    if (_paymentMethod == 'Pix') {
      return Icons.pix_rounded;
    }

    return Icons.send_rounded;
  }

  Future<void> _handlePrimaryCheckoutAction() async {
    if (_confirmingOrder || _pixFlowActive || _loadingProfile) {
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
    final address = await showModalBottomSheet<_AddressData>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _AddressFormSheet(initialAddress: _addressData);
      },
    );

    if (address == null || !mounted) {
      return;
    }

    setState(() {
      _addressData = address;
      _deliveryAddress = address.fullAddress;
      _addressFromProfile = false;
      _pendingPixOrder = null;
    });

    _syncDeliveryFeeWithNeighborhood(address.neighborhood);
    _showMessage('Endereço selecionado para este pedido.');
  }

  Future<void> _openPaymentMethods() async {
    if (_confirmingOrder || _pixFlowActive) {
      return;
    }

    final previousMethod = _paymentMethod;

    final selectedMethod = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _PaymentMethodSheet(selectedMethod: _paymentMethod);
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
    if (selectedMethod == 'Pix' && mounted) {
      await Future<void>.delayed(Duration.zero);

      if (!mounted) return;

      await _startPixFlow();
    }
  }

  void _applyCoupon() {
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

  OrderRecord _createPendingPixOrder() {
    final existingOrder = _pendingPixOrder;

    if (existingOrder != null) {
      return existingOrder;
    }

    final now = DateTime.now();
    final milliseconds = now.millisecondsSinceEpoch.toString();
    final orderNumber = '#${milliseconds.substring(milliseconds.length - 10)}';

    final order = OrderRecord(
      id: orderNumber,
      restaurantName: widget.restaurantName,
      total: _total,
      paymentMethod: 'Pix',
      deliveryAddress: _deliveryAddress!,
      createdAt: now,
      status: OrderStatus.awaitingPayment,
    );

    _pendingPixOrder = order;
    return order;
  }

  Future<OrderRecord> _registerOrder() async {
    if (_registeredOrder != null) {
      return _registeredOrder!;
    }

    final now = DateTime.now();

    final milliseconds = now.millisecondsSinceEpoch.toString();

    final orderNumber = '#${milliseconds.substring(milliseconds.length - 6)}';

    final order = OrderRecord(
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
      paymentMethod: order.paymentMethod,
      deliveryAddress: order.deliveryAddress,
      deliveryDescription: _deliveryDescriptionController.text.trim(),
      createdAt: order.createdAt,
    ).timeout(const Duration(seconds: 20));

    await OrderStore.addOrder(order);

    _registeredOrder = order;

    return order;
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

    if (_paymentMethod == 'Pix') {
      await _startPixFlow();
      return;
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

    final whatsappOpened = await _openRestaurantWhatsApp(registeredOrder);

    if (!mounted || !whatsappOpened) {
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

    final whatsappOpened = await _openRestaurantWhatsApp(confirmedOrder);

    if (!mounted || !whatsappOpened) {
      return;
    }

    _openOrderTracking(confirmedOrder);
  }

  void _goBackToMenu() {
    if (_confirmingOrder) {
      return;
    }

    Navigator.maybePop(context);
  }

  Future<void> _cancelOrder() async {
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
        return Icons.pix_rounded;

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
                  title: 'Bairro e taxa de entrega',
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
                  title: _paymentMethod ?? 'Escolher pagamento',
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
      title: _profileComplete && name.isNotEmpty
          ? name
          : 'Informe seus dados',
      subtitle: _profileComplete
          ? '${_formatPhone(phone)} • Toque para revisar'
          : 'Nome e WhatsApp para identificar e enviar o pedido',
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
    if (_loadingDeliveryFees) {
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
                'Carregando taxas por bairro...',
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

    if (_deliveryFees.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _deliveryFeesLoadFailed
                ? const Color(0xFFFFC9C4)
                : _borderColor,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.info_outline_rounded,
              color: _accentColor,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Taxas por bairro não encontradas',
                    style: TextStyle(
                      color: _primaryColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.deliveryFee == 0
                        ? 'O restaurante está usando a taxa padrão gratuita.'
                        : 'Taxa padrão atual: '
                            '${_formatPrice(widget.deliveryFee)}.',
                    style: const TextStyle(
                      color: _mutedColor,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final selectedFee = _selectedDeliveryFee;
    final selectedNeighborhood = _selectedDeliveryNeighborhood;

    return _buildActionCard(
      icon: Icons.delivery_dining_rounded,
      title: selectedNeighborhood ?? 'Escolher bairro',
      subtitle: selectedFee == null
          ? 'Selecione o bairro para calcular a taxa'
          : selectedFee == 0
          ? 'Entrega grátis para este bairro'
          : 'Taxa de entrega: ${_formatPrice(selectedFee)}',
      completed: selectedFee != null,
      onTap: _openDeliveryNeighborhoodPicker,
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
    final waitingForNeighborhood =
        _usesNeighborhoodDeliveryFees && !_deliveryFeeSelected;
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
                ? 'Escolha o bairro'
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
            value: _formatPrice(_total),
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
        child: Center(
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
                      _formatPrice(_total),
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
                                    Icon(
                                      _primaryCheckoutActionIcon,
                                      size: 21,
                                    ),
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

  _AddressData copyWith({
    String? street,
    String? number,
    String? neighborhood,
    String? complement,
  }) {
    return _AddressData(
      street: street ?? this.street,
      number: number ?? this.number,
      neighborhood: neighborhood ?? this.neighborhood,
      complement: complement ?? this.complement,
    );
  }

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

class _AddressFormSheet extends StatefulWidget {
  final _AddressData? initialAddress;

  const _AddressFormSheet({this.initialAddress});

  @override
  State<_AddressFormSheet> createState() {
    return _AddressFormSheetState();
  }
}

class _AddressFormSheetState extends State<_AddressFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _streetController;

  late final TextEditingController _numberController;

  late final TextEditingController _neighborhoodController;

  late final TextEditingController _complementController;

  @override
  void initState() {
    super.initState();

    final initial = widget.initialAddress;

    _streetController = TextEditingController(text: initial?.street ?? '');

    _numberController = TextEditingController(text: initial?.number ?? '');

    _neighborhoodController = TextEditingController(
      text: initial?.neighborhood ?? '',
    );

    _complementController = TextEditingController(
      text: initial?.complement ?? '',
    );
  }

  @override
  void dispose() {
    _streetController.dispose();
    _numberController.dispose();
    _neighborhoodController.dispose();
    _complementController.dispose();

    super.dispose();
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obrigatório';
    }

    return null;
  }

  void _saveAddress() {
    final valid = _formKey.currentState?.validate() ?? false;

    if (!valid) {
      return;
    }

    Navigator.pop(
      context,
      _AddressData(
        street: _streetController.text.trim(),
        number: _numberController.text.trim(),
        neighborhood: _neighborhoodController.text.trim(),
        complement: _complementController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.90,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(29)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                24 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 45,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD5DADF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Row(
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          color: _accentColor,
                          size: 27,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Endereço de entrega',
                          style: TextStyle(
                            color: _primaryColor,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Confira ou altere o endereço deste pedido.',
                      style: TextStyle(
                        color: _mutedColor,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 21),
                    _buildTextField(
                      controller: _streetController,
                      label: 'Rua',
                      icon: Icons.location_on_outlined,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 13),
                    _buildTextField(
                      controller: _numberController,
                      label: 'Número',
                      icon: Icons.numbers_rounded,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 13),
                    _buildTextField(
                      controller: _neighborhoodController,
                      label: 'Bairro',
                      icon: Icons.map_outlined,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 13),
                    _buildTextField(
                      controller: _complementController,
                      label: 'Complemento (opcional)',
                      icon: Icons.home_outlined,
                      required: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (value) {
                        _saveAddress();
                      },
                    ),
                    const SizedBox(height: 21),
                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: FilledButton.icon(
                        onPressed: _saveAddress,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text(
                          'Usar este endereço',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _primaryColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(17),
                          ),
                        ),
                      ),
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    bool required = true,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      validator: required ? _requiredValidator : null,
      onFieldSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _accentColor),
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFB42318)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFB42318), width: 1.5),
        ),
      ),
    );
  }
}

class _PaymentMethodSheet extends StatelessWidget {
  final String? selectedMethod;

  const _PaymentMethodSheet({required this.selectedMethod});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(29)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 45,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD5DADF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Forma de pagamento',
                      style: TextStyle(
                        color: _primaryColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Escolha como deseja pagar seu pedido.',
                      style: TextStyle(color: _mutedColor, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 17),
                  _buildOption(
                    context: context,
                    icon: Icons.pix_rounded,
                    title: 'Pix',
                    subtitle: 'Pagamento rápido via Pix',
                  ),
                  const SizedBox(height: 9),
                  _buildOption(
                    context: context,
                    icon: Icons.credit_card_rounded,
                    title: 'Cartão de crédito',
                    subtitle: 'Pagamento na entrega',
                  ),
                  const SizedBox(height: 9),
                  _buildOption(
                    context: context,
                    icon: Icons.payments_outlined,
                    title: 'Dinheiro',
                    subtitle: 'Pagamento na entrega',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOption({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = selectedMethod == title;

    return Material(
      color: selected ? const Color(0xFFFFF3EF) : _backgroundColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () {
          Navigator.pop(context, title);
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? _accentColor : _borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: selected ? _accentColor : _primaryColor,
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
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(color: _mutedColor, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? _accentColor : const Color(0xFFA6B0B5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
