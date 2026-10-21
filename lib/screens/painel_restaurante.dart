import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class PainelRestaurante extends StatefulWidget {
  const PainelRestaurante({super.key});

  @override
  State<PainelRestaurante> createState() => _PainelRestauranteState();
}

class _PainelRestauranteState extends State<PainelRestaurante> {
  static const Color _yellow = Color(0xFFFFC400);
  static const Color _text = Color(0xFF1C1C1C);
  static const Color _background = Color(0xFFF7F7F7);
  static const Color _border = Color(0xFFE8E8E8);

  final TextEditingController _restaurantIdController = TextEditingController();

  bool _loadingRestaurant = true;
  String _activeRestaurantId = '';
  String _restaurantName = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadRestaurantContext();
  }

  @override
  void dispose() {
    _restaurantIdController.dispose();
    super.dispose();
  }

  Future<void> _loadRestaurantContext() async {
    setState(() {
      _loadingRestaurant = true;
      _errorMessage = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user != null) {
        final link = await FirebaseFirestore.instance
            .collection('restaurant_users')
            .doc(user.uid)
            .get();

        final data = link.data();
        final restaurantId = data?['restaurantId']?.toString().trim() ?? '';

        if (restaurantId.isNotEmpty) {
          _restaurantIdController.text = restaurantId;
          await _activateRestaurant(restaurantId);
          return;
        }
      }

      if (!mounted) return;
      setState(() {
        _loadingRestaurant = false;
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingRestaurant = false;
        _errorMessage = 'Não foi possível identificar o restaurante (${error.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingRestaurant = false;
      });
    }
  }

  Future<void> _activateRestaurant(String rawRestaurantId) async {
    final restaurantId = rawRestaurantId.trim();

    if (restaurantId.isEmpty) {
      setState(() {
        _activeRestaurantId = '';
        _restaurantName = '';
        _loadingRestaurant = false;
        _errorMessage = 'Informe o ID do restaurante.';
      });
      return;
    }

    setState(() {
      _loadingRestaurant = true;
      _errorMessage = null;
    });

    try {
      final document = await FirebaseFirestore.instance
          .collection('restaurantes')
          .doc(restaurantId)
          .get();

      if (!document.exists) {
        throw StateError('Restaurante não encontrado no Firestore.');
      }

      final data = document.data() ?? <String, dynamic>{};
      final name = (data['restaurantName'] ?? data['name'] ?? restaurantId)
          .toString()
          .trim();

      if (!mounted) return;
      setState(() {
        _activeRestaurantId = restaurantId;
        _restaurantName = name.isEmpty ? restaurantId : name;
        _loadingRestaurant = false;
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _activeRestaurantId = '';
        _restaurantName = '';
        _loadingRestaurant = false;
        _errorMessage = error.code == 'permission-denied'
            ? 'Sem permissão para acessar esse restaurante.'
            : 'Não foi possível carregar o restaurante.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _activeRestaurantId = '';
        _restaurantName = '';
        _loadingRestaurant = false;
        _errorMessage = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _productsStream() {
    return FirebaseFirestore.instance
        .collection('produtos')
        .where('restaurantId', isEqualTo: _activeRestaurantId)
        .snapshots();
  }

  Future<void> _openProductEditor({
    QueryDocumentSnapshot<Map<String, dynamic>>? productDocument,
  }) async {
    if (_activeRestaurantId.isEmpty) return;

    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _ProductEditorSheet(
          restaurantId: _activeRestaurantId,
          productId: productDocument?.id,
          initialData: productDocument?.data(),
        );
      },
    );

    if (!mounted || changed != true) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Produto salvo no cardápio.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _deleteProduct(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    final data = document.data();
    final name = (data['name'] ?? 'Produto').toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Excluir produto?'),
          content: Text('O produto “$name” será removido do cardápio.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              child: const Text('Excluir'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await document.reference.delete();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Produto excluído.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.code == 'permission-denied'
                ? 'Sem permissão para excluir esse produto.'
                : 'Não foi possível excluir o produto.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatPrice(dynamic value) {
    final number = value is num ? value.toDouble() : 0.0;
    return 'R\$ ${number.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text(
          'Painel Restaurante',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      floatingActionButton: _activeRestaurantId.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openProductEditor,
              backgroundColor: _yellow,
              foregroundColor: _text,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Novo produto',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loadingRestaurant) {
      return const Center(
        child: CircularProgressIndicator(color: _yellow),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 110),
      children: [
        _buildRestaurantSelector(),
        const SizedBox(height: 18),
        if (_activeRestaurantId.isNotEmpty) ...[
          _buildHeader(),
          const SizedBox(height: 18),
          _buildProducts(),
        ],
      ],
    );
  }

  Widget _buildRestaurantSelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Restaurante',
            style: TextStyle(
              color: _text,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'O painel tenta identificar o restaurante pelo login. Se não encontrar, informe o ID do documento em restaurantes.',
            style: TextStyle(color: Color(0xFF74777C), height: 1.4),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _restaurantIdController,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'ID do restaurante',
              hintText: 'Ex.: caseirinhos-da-tai',
              prefixIcon: const Icon(Icons.storefront_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            onSubmitted: _activateRestaurant,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: () => _activateRestaurant(_restaurantIdController.text),
              style: FilledButton.styleFrom(
                backgroundColor: _yellow,
                foregroundColor: _text,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: const Icon(Icons.sync_rounded),
              label: const Text(
                'Carregar cardápio',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: TextStyle(
                color: Colors.red.shade700,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _text,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _yellow,
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Icon(Icons.restaurant_menu_rounded, color: _text),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _restaurantName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _activeRestaurantId,
                  style: const TextStyle(
                    color: Color(0xFFBFC2C5),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProducts() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _productsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator(color: _yellow)),
          );
        }

        if (snapshot.hasError) {
          return _messageCard(
            Icons.cloud_off_rounded,
            'Não foi possível carregar os produtos.',
          );
        }

        final docs = [...?snapshot.data?.docs];
        docs.sort((a, b) {
          final first = (a.data()['name'] ?? '').toString().toLowerCase();
          final second = (b.data()['name'] ?? '').toString().toLowerCase();
          return first.compareTo(second);
        });

        if (docs.isEmpty) {
          return _messageCard(
            Icons.inventory_2_outlined,
            'Nenhum produto cadastrado. Clique em “Novo produto”.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Cardápio',
                    style: TextStyle(
                      color: _text,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  '${docs.length} produtos',
                  style: const TextStyle(
                    color: Color(0xFF74777C),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...docs.map(_buildProductCard),
          ],
        );
      },
    );
  }

  Widget _buildProductCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final name = (data['name'] ?? 'Produto').toString();
    final category = (data['category'] ?? 'Outros').toString();
    final available = data['isAvailable'] == true;
    final rawGroups = data['optionGroups'];
    final groupCount = rawGroups is List ? rawGroups.length : 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _yellow.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(Icons.fastfood_outlined, color: _text),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$category • ${_formatPrice(data['price'])}',
                  style: const TextStyle(color: Color(0xFF74777C)),
                ),
                if (groupCount > 0) ...[
                  const SizedBox(height: 5),
                  Text(
                    '$groupCount grupos de personalização',
                    style: const TextStyle(
                      color: Color(0xFF9A6D00),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                Text(
                  available ? 'Disponível' : 'Indisponível',
                  style: TextStyle(
                    color: available ? const Color(0xFF218C4A) : Colors.red.shade700,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Editar',
            onPressed: () => _openProductEditor(productDocument: doc),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Excluir',
            onPressed: () => _deleteProduct(doc),
            icon: Icon(Icons.delete_outline, color: Colors.red.shade700),
          ),
        ],
      ),
    );
  }

  Widget _messageCard(IconData icon, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: const Color(0xFF74777C)),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF74777C),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductEditorSheet extends StatefulWidget {
  const _ProductEditorSheet({
    required this.restaurantId,
    this.productId,
    this.initialData,
  });

  final String restaurantId;
  final String? productId;
  final Map<String, dynamic>? initialData;

  @override
  State<_ProductEditorSheet> createState() => _ProductEditorSheetState();
}

class _ProductEditorSheetState extends State<_ProductEditorSheet> {
  static const Color _yellow = Color(0xFFFFC400);
  static const Color _text = Color(0xFF1C1C1C);
  static const Color _border = Color(0xFFE8E8E8);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _categoryController;
  late final TextEditingController _priceController;
  late final TextEditingController _imageUrlController;

  final List<_GroupDraft> _groups = [];
  bool _available = true;
  bool _saving = false;

  bool get _editing => widget.productId != null;

  @override
  void initState() {
    super.initState();
    final data = widget.initialData ?? <String, dynamic>{};

    _nameController = TextEditingController(text: (data['name'] ?? '').toString());
    _descriptionController = TextEditingController(
      text: (data['description'] ?? '').toString(),
    );
    _categoryController = TextEditingController(
      text: (data['category'] ?? 'Outros').toString(),
    );
    _priceController = TextEditingController(
      text: _moneyText(data['price']),
    );
    _imageUrlController = TextEditingController(
      text: (data['imageUrl'] ?? '').toString(),
    );
    _available = data['isAvailable'] is bool ? data['isAvailable'] as bool : true;

    final rawGroups = data['optionGroups'];
    if (rawGroups is List) {
      for (final rawGroup in rawGroups) {
        if (rawGroup is! Map) continue;
        _groups.add(_GroupDraft.fromMap(Map<String, dynamic>.from(rawGroup)));
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _priceController.dispose();
    _imageUrlController.dispose();
    for (final group in _groups) {
      group.dispose();
    }
    super.dispose();
  }

  String _moneyText(dynamic value) {
    if (value is! num) return '';
    return value.toDouble().toStringAsFixed(2).replaceAll('.', ',');
  }

  double? _parseMoney(String value) {
    var normalized = value.trim().replaceAll('R\$', '').replaceAll(' ', '');
    if (normalized.contains(',')) {
      normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
    }
    return double.tryParse(normalized);
  }

  String _slug(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  void _applyCaseirinhosTemplate() {
    for (final group in _groups) {
      group.dispose();
    }

    setState(() {
      _groups
        ..clear()
        ..addAll([
          _GroupDraft.template('tamanho', 'Tamanho', isRequired: true, max: 1),
          _GroupDraft.template('massa', 'Massa', isRequired: true, max: 1),
          _GroupDraft.template('recheio', 'Recheio', isRequired: true, max: 1),
          _GroupDraft.template('cobertura', 'Cobertura', isRequired: true, max: 1),
          _GroupDraft.template('extras', 'Extras', isRequired: false, max: 10),
        ]);
    });
  }

  void _addGroup() {
    setState(() {
      _groups.add(
        _GroupDraft.template(
          'grupo-${_groups.length + 1}',
          '',
          isRequired: false,
          max: 1,
        ),
      );
    });
  }

  void _removeGroup(int index) {
    final removed = _groups.removeAt(index);
    removed.dispose();
    setState(() {});
  }

  String? _validateGroups() {
    final usedIds = <String>{};

    for (var groupIndex = 0; groupIndex < _groups.length; groupIndex++) {
      final group = _groups[groupIndex];
      final name = group.nameController.text.trim();
      final min = int.tryParse(group.minController.text.trim());
      final max = int.tryParse(group.maxController.text.trim());

      if (name.isEmpty) {
        return 'Informe o nome do grupo ${groupIndex + 1}.';
      }
      if (min == null || min < 0) {
        return 'Mínimo inválido no grupo “$name”.';
      }
      if (max == null || max < 1 || max < min) {
        return 'Máximo inválido no grupo “$name”.';
      }
      if (group.isRequired && min < 1) {
        return 'O grupo obrigatório “$name” precisa ter mínimo 1.';
      }

      final groupId = _slug(group.id.isEmpty ? name : group.id);
      if (groupId.isEmpty || !usedIds.add(groupId)) {
        return 'Cada grupo precisa ter um identificador diferente.';
      }

      if (group.options.isEmpty) {
        return 'Adicione pelo menos uma opção em “$name”.';
      }

      for (var optionIndex = 0; optionIndex < group.options.length; optionIndex++) {
        final option = group.options[optionIndex];
        final optionName = option.nameController.text.trim();
        final optionPrice = _parseMoney(option.priceController.text);
        if (optionName.isEmpty) {
          return 'Informe o nome da opção ${optionIndex + 1} em “$name”.';
        }
        if (optionPrice == null || optionPrice < 0) {
          return 'Preço inválido em “$optionName”.';
        }
      }
    }

    return null;
  }

  List<Map<String, dynamic>> _optionGroupsPayload() {
    return _groups.map((group) {
      final name = group.nameController.text.trim();
      final id = _slug(group.id.isEmpty ? name : group.id);
      final min = int.parse(group.minController.text.trim());
      final max = int.parse(group.maxController.text.trim());

      return <String, dynamic>{
        'id': id,
        'name': name,
        'required': group.isRequired,
        'minSelections': min,
        'maxSelections': max,
        'options': group.options.asMap().entries.map((entry) {
          final option = entry.value;
          final optionName = option.nameController.text.trim();
          final optionId = _slug(
            option.id.isEmpty ? '$id-${entry.key + 1}-$optionName' : option.id,
          );
          return <String, dynamic>{
            'id': optionId,
            'name': optionName,
            'price': _parseMoney(option.priceController.text) ?? 0,
          };
        }).toList(),
      };
    }).toList();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final price = _parseMoney(_priceController.text);
    if (price == null || price < 0) {
      _showMessage('Informe um preço válido.');
      return;
    }

    final groupsError = _validateGroups();
    if (groupsError != null) {
      _showMessage(groupsError);
      return;
    }

    setState(() => _saving = true);

    try {
      final collection = FirebaseFirestore.instance.collection('produtos');
      final reference = widget.productId == null
          ? collection.doc()
          : collection.doc(widget.productId);

      final payload = <String, dynamic>{
        'restaurantId': widget.restaurantId,
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'category': _categoryController.text.trim(),
        'price': price,
        'imageUrl': _imageUrlController.text.trim(),
        'isAvailable': _available,
        'optionGroups': _optionGroupsPayload(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (!_editing) {
        payload['createdAt'] = FieldValue.serverTimestamp();
      }

      await reference.set(payload, SetOptions(merge: true));

      if (!mounted) return;
      Navigator.pop(context, true);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(
        error.code == 'permission-denied'
            ? 'Sem permissão para salvar produtos.'
            : 'Não foi possível salvar o produto.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ),
      );
  }

  InputDecoration _decoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _yellow, width: 1.7),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.94,
      decoration: const BoxDecoration(
        color: Color(0xFFF7F7F7),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _editing ? 'Editar produto' : 'Novo produto',
                    style: const TextStyle(
                      color: _text,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                children: [
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: _decoration('Nome do produto'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Informe o nome do produto.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descriptionController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: _decoration('Descrição'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _categoryController,
                    decoration: _decoration('Categoria'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Informe a categoria.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _priceController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: _decoration('Preço base', hint: '0,00'),
                    validator: (value) {
                      final parsed = _parseMoney(value ?? '');
                      return parsed == null || parsed < 0
                          ? 'Informe um preço válido.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _imageUrlController,
                    keyboardType: TextInputType.url,
                    decoration: _decoration('URL da imagem (opcional)'),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _available,
                    activeTrackColor: _yellow,
                    title: const Text(
                      'Produto disponível',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    onChanged: (value) => setState(() => _available = value),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Personalização do produto',
                          style: TextStyle(
                            color: _text,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Crie grupos como tamanho, massa, recheio, cobertura e extras.',
                          style: TextStyle(color: Color(0xFF74777C), height: 1.35),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _applyCaseirinhosTemplate,
                            icon: const Icon(Icons.cake_outlined),
                            label: const Text('Usar modelo Caseirinhos'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (_groups.isEmpty)
                          const Text(
                            'Sem grupos. O produto continuará funcionando como um produto normal.',
                            style: TextStyle(color: Color(0xFF74777C)),
                          )
                        else
                          ...List.generate(_groups.length, (index) {
                            return _buildGroupEditor(index, _groups[index]);
                          }),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _addGroup,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Adicionar grupo'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _border)),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: _yellow,
                    foregroundColor: _text,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    ),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.3,
                            color: _text,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _saving ? 'Salvando...' : 'Salvar produto',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupEditor(int index, _GroupDraft group) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Grupo ${index + 1}',
                  style: const TextStyle(
                    color: _text,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remover grupo',
                onPressed: () => _removeGroup(index),
                icon: Icon(Icons.delete_outline, color: Colors.red.shade700),
              ),
            ],
          ),
          TextField(
            controller: group.nameController,
            decoration: _decoration('Nome do grupo', hint: 'Ex.: Massa'),
          ),
          const SizedBox(height: 10),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: group.isRequired,
            activeTrackColor: _yellow,
            title: const Text(
              'Obrigatório',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            onChanged: (value) {
              setState(() {
                group.isRequired = value;
                if (value && (int.tryParse(group.minController.text) ?? 0) < 1) {
                  group.minController.text = '1';
                }
                if (!value && group.minController.text.trim().isEmpty) {
                  group.minController.text = '0';
                }
              });
            },
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: group.minController,
                  keyboardType: TextInputType.number,
                  decoration: _decoration('Mínimo'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: group.maxController,
                  keyboardType: TextInputType.number,
                  decoration: _decoration('Máximo'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Opções',
              style: TextStyle(color: _text, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(group.options.length, (optionIndex) {
            final option = group.options[optionIndex];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: option.nameController,
                      decoration: _decoration('Opção', hint: 'Ex.: Chocolate'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: option.priceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: _decoration('Adicional', hint: '0,00'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover opção',
                    onPressed: () {
                      final removed = group.options.removeAt(optionIndex);
                      removed.dispose();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            );
          }),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  group.options.add(_OptionDraft());
                });
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Adicionar opção'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupDraft {
  _GroupDraft({
    required this.id,
    required String name,
    required this.isRequired,
    required int min,
    required int max,
    List<_OptionDraft>? options,
  })  : nameController = TextEditingController(text: name),
        minController = TextEditingController(text: '$min'),
        maxController = TextEditingController(text: '$max'),
        options = options ?? <_OptionDraft>[];

  factory _GroupDraft.template(
    String id,
    String name, {
    required bool isRequired,
    required int max,
  }) {
    return _GroupDraft(
      id: id,
      name: name,
      isRequired: isRequired,
      min: isRequired ? 1 : 0,
      max: max,
      options: [_OptionDraft()],
    );
  }

  factory _GroupDraft.fromMap(Map<String, dynamic> data) {
    final rawOptions = data['options'];
    final options = <_OptionDraft>[];

    if (rawOptions is List) {
      for (final raw in rawOptions) {
        if (raw is Map) {
          options.add(_OptionDraft.fromMap(Map<String, dynamic>.from(raw)));
        }
      }
    }

    final isRequired = data['required'] == true;
    final min = data['minSelections'] is num
        ? (data['minSelections'] as num).toInt()
        : isRequired
            ? 1
            : 0;
    final max = data['maxSelections'] is num
        ? (data['maxSelections'] as num).toInt()
        : 1;

    return _GroupDraft(
      id: (data['id'] ?? '').toString(),
      name: (data['name'] ?? '').toString(),
      isRequired: isRequired,
      min: min,
      max: max < 1 ? 1 : max,
      options: options,
    );
  }

  String id;
  final TextEditingController nameController;
  final TextEditingController minController;
  final TextEditingController maxController;
  bool isRequired;
  final List<_OptionDraft> options;

  void dispose() {
    nameController.dispose();
    minController.dispose();
    maxController.dispose();
    for (final option in options) {
      option.dispose();
    }
  }
}

class _OptionDraft {
  _OptionDraft({this.id = '', String name = '', String price = '0,00'})
      : nameController = TextEditingController(text: name),
        priceController = TextEditingController(text: price);

  factory _OptionDraft.fromMap(Map<String, dynamic> data) {
    final price = data['price'] is num
        ? (data['price'] as num).toDouble().toStringAsFixed(2).replaceAll('.', ',')
        : '0,00';
    return _OptionDraft(
      id: (data['id'] ?? '').toString(),
      name: (data['name'] ?? '').toString(),
      price: price,
    );
  }

  String id;
  final TextEditingController nameController;
  final TextEditingController priceController;

  void dispose() {
    nameController.dispose();
    priceController.dispose();
  }
}
