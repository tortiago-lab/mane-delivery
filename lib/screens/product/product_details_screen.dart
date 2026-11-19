import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/product.dart';
import '../../theme/restaurant_menu_branding.dart';

class ProductOptionGroup {
  final String id;
  final String nome;
  final bool obrigatorio;
  final int minSelecoes;
  final int maxSelecoes;
  final List<AdicionalProduto> opcoes;

  const ProductOptionGroup({
    required this.id,
    required this.nome,
    required this.obrigatorio,
    required this.minSelecoes,
    required this.maxSelecoes,
    this.opcoes = const [],
  });

  bool get selecaoUnica => maxSelecoes == 1;
}

class ProductDetailsScreen extends StatefulWidget {
  final Produto produto;
  final ItemCarrinho? itemInicial;
  final List<ProductOptionGroup> optionGroups;
  final RestaurantMenuBranding branding;

  const ProductDetailsScreen({
    super.key,
    required this.produto,
    this.itemInicial,
    this.optionGroups = const [],
    this.branding = RestaurantMenuBranding.defaults,
  });

  @override
  State<ProductDetailsScreen> createState() {
    return _ProductDetailsScreenState();
  }
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  // Sem configuração, mantém exatamente as cores legadas do Mané.
  Color get primaryColor => widget.branding.inkColor;
  static const Color primaryDarkColor = Color(0xFF1C1C1C);
  Color get accentColor => widget.branding.color;
  Color get accentLightColor => widget.branding.configured
      ? widget.branding.color
      : const Color(0xFFFFD84D);
  Color get accentDarkColor => widget.branding.color;
  Color get onAccentColor => widget.branding.onColor;
  Color get priceColor =>
      widget.branding.configured ? widget.branding.inkColor : accentColor;
  static const Color backgroundColor = Color(0xFFFFFFFF);
  static const Color surfaceColor = Colors.white;
  static const Color surfaceSoftColor = Color(0xFFF7F7F7);
  static const Color textColor = Color(0xFF1B1B1B);
  static const Color mutedColor = Color(0xFF74777C);
  static const Color borderColor = Color(0xFFE8E8E8);

  late final TextEditingController _observationController;

  final Set<int> _selectedExtraIds = {};

  int _quantity = 1;

  @override
  void initState() {
    super.initState();

    final initialItem = widget.itemInicial;

    if (initialItem != null) {
      _quantity = initialItem.quantidade;

      _selectedExtraIds.addAll(
        initialItem.adicionaisSelecionados.map((adicional) => adicional.id),
      );
    }

    _observationController = TextEditingController(
      text: initialItem?.observacao ?? '',
    );
  }

  @override
  void dispose() {
    _observationController.dispose();
    super.dispose();
  }

  List<AdicionalProduto> get _selectedAdditions {
    final groups = widget.optionGroups;

    if (groups.isNotEmpty) {
      final selected = <AdicionalProduto>[];

      for (final group in groups) {
        for (final option in group.opcoes) {
          if (_selectedExtraIds.contains(option.id)) {
            selected.add(
              AdicionalProduto(
                id: option.id,
                nome: '${group.nome}: ${option.nome}',
                preco: option.preco,
              ),
            );
          }
        }
      }

      return selected;
    }

    return widget.produto.adicionaisDisponiveis
        .where((adicional) => _selectedExtraIds.contains(adicional.id))
        .toList();
  }

  double get _unitPrice {
    final extrasPrice = _selectedAdditions.fold<double>(
      0,
      (total, adicional) => total + adicional.preco,
    );

    return widget.produto.preco + extrasPrice;
  }

  double get _totalPrice {
    return _unitPrice * _quantity;
  }

  bool get _configurationValid {
    final groups = widget.optionGroups;

    if (groups.isEmpty) {
      return true;
    }

    for (final group in groups) {
      final selectedCount = group.opcoes
          .where((option) => _selectedExtraIds.contains(option.id))
          .length;

      if (selectedCount < group.minSelecoes) {
        return false;
      }

      if (selectedCount > group.maxSelecoes) {
        return false;
      }
    }

    return true;
  }

  int get _missingRequiredGroups {
    return widget.optionGroups.where((group) {
      final selectedCount = group.opcoes
          .where((option) => _selectedExtraIds.contains(option.id))
          .length;
      return selectedCount < group.minSelecoes;
    }).length;
  }

  String _formatPrice(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  void _toggleExtra(AdicionalProduto adicional) {
    setState(() {
      if (_selectedExtraIds.contains(adicional.id)) {
        _selectedExtraIds.remove(adicional.id);
      } else {
        _selectedExtraIds.add(adicional.id);
      }
    });
  }

  void _toggleGroupOption(ProductOptionGroup group, AdicionalProduto option) {
    setState(() {
      final selected = _selectedExtraIds.contains(option.id);

      if (selected) {
        _selectedExtraIds.remove(option.id);
        return;
      }

      final groupIds = group.opcoes.map((item) => item.id).toSet();
      final selectedInGroup = _selectedExtraIds.intersection(groupIds);

      if (group.maxSelecoes == 1) {
        _selectedExtraIds.removeAll(groupIds);
        _selectedExtraIds.add(option.id);
        return;
      }

      if (selectedInGroup.length >= group.maxSelecoes) {
        return;
      }

      _selectedExtraIds.add(option.id);
    });
  }

  void _increaseQuantity() {
    setState(() {
      _quantity++;
    });
  }

  void _decreaseQuantity() {
    if (_quantity <= 1) {
      return;
    }

    setState(() {
      _quantity--;
    });
  }

  void _addToCart() {
    if (!_configurationValid) {
      return;
    }

    final item = ItemCarrinho(
      produto: widget.produto,
      quantidade: _quantity,
      adicionaisSelecionados: _selectedAdditions,
      observacao: _observationController.text.trim(),
    );

    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.produto;

    return Theme(
      data: widget.branding.theme(Theme.of(context)),
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 290,
              pinned: true,
              stretch: true,
              elevation: 0,
              backgroundColor: backgroundColor,
              foregroundColor: primaryDarkColor,
              surfaceTintColor: backgroundColor,
              leading: Padding(
                padding: const EdgeInsets.all(8),
                child: Material(
                  color: surfaceColor.withValues(alpha: 0.92),
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: IconButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              ),
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                stretchModes: const [StretchMode.zoomBackground],
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildProductImage(product.imagem),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x55000000),
                            Colors.transparent,
                            Color(0x33000000),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.nome,
                      style: const TextStyle(
                        color: textColor,
                        fontSize: 25,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (product.descricao.trim().isNotEmpty) ...[
                      const SizedBox(height: 9),
                      Text(
                        product.descricao,
                        style: const TextStyle(
                          color: mutedColor,
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: 15),
                    Text(
                      widget.optionGroups.isNotEmpty
                          ? 'A partir de ${_formatPrice(product.preco)}'
                          : _formatPrice(product.preco),
                      style: TextStyle(
                        color: priceColor,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 27),
                    _buildExtrasSection(),
                    const SizedBox(height: 26),
                    _buildObservationSection(),
                    const SizedBox(height: 26),
                    _buildQuantitySection(),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildBottomButton(),
      ),
    );
  }

  Widget _buildProductImage(String imageUrl) {
    if (imageUrl.trim().isEmpty) {
      return _buildImagePlaceholder();
    }

    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return _buildImagePlaceholder();
      },
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) {
          return child;
        }

        return Container(
          color: surfaceSoftColor,
          alignment: Alignment.center,
          child: CircularProgressIndicator(color: accentColor, strokeWidth: 3),
        );
      },
    );
  }

  Widget _buildImagePlaceholder() {
    return Container(
      color: surfaceSoftColor,
      alignment: Alignment.center,
      child: Icon(Icons.fastfood_rounded, color: accentColor, size: 65),
    );
  }

  Widget _buildExtrasSection() {
    final groups = widget.optionGroups;

    if (groups.isNotEmpty) {
      return _buildOptionGroupsSection(groups);
    }

    final extras = widget.produto.adicionaisDisponiveis;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Extras',
          style: TextStyle(
            color: textColor,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Marque os adicionais que deseja colocar no pedido',
          style: TextStyle(color: mutedColor, fontSize: 14),
        ),
        const SizedBox(height: 13),
        if (extras.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderColor),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: mutedColor),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Este produto não possui adicionais.',
                    style: TextStyle(color: mutedColor),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
            ),
            child: Column(children: extras.map(_buildExtraOption).toList()),
          ),
      ],
    );
  }

  Widget _buildOptionGroupsSection(List<ProductOptionGroup> groups) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Monte do seu jeito',
          style: TextStyle(
            color: textColor,
            fontSize: 21,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Complete as opções abaixo para personalizar seu pedido.',
          style: TextStyle(color: mutedColor, fontSize: 14, height: 1.35),
        ),
        const SizedBox(height: 16),
        ...groups.asMap().entries.map(
          (entry) => _buildOptionGroup(entry.value, entry.key + 1),
        ),
      ],
    );
  }

  Widget _buildOptionGroup(ProductOptionGroup group, int position) {
    final selectedCount = group.opcoes
        .where((option) => _selectedExtraIds.contains(option.id))
        .length;
    final complete = selectedCount >= group.minSelecoes;

    String ruleText;
    if (group.maxSelecoes == 1) {
      ruleText = 'Escolha 1 opção';
    } else if (group.minSelecoes == 0) {
      ruleText = 'Escolha até ${group.maxSelecoes}';
    } else if (group.minSelecoes == group.maxSelecoes) {
      ruleText = 'Escolha ${group.maxSelecoes} opções';
    } else {
      ruleText = 'Escolha de ${group.minSelecoes} a ${group.maxSelecoes}';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: complete || group.minSelecoes == 0
              ? borderColor
              : accentColor.withValues(alpha: 0.65),
          width: complete || group.minSelecoes == 0 ? 1 : 1.4,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    '$position',
                    style: const TextStyle(
                      color: primaryDarkColor,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              group.nome,
                              style: const TextStyle(
                                color: textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: group.obrigatorio
                                  ? accentColor.withValues(alpha: 0.15)
                                  : surfaceSoftColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              group.obrigatorio ? 'Obrigatório' : 'Opcional',
                              style: TextStyle(
                                color: group.obrigatorio
                                    ? (widget.branding.configured
                                          ? widget.branding.inkColor
                                          : const Color(0xFF7A5B00))
                                    : mutedColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ruleText,
                        style: const TextStyle(
                          color: mutedColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...group.opcoes.map((option) => _buildGroupOption(group, option)),
        ],
      ),
    );
  }

  Widget _buildGroupOption(ProductOptionGroup group, AdicionalProduto option) {
    final selected = _selectedExtraIds.contains(option.id);
    final singleSelection = group.maxSelecoes == 1;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          final groupIds = group.opcoes.map((item) => item.id).toSet();
          final selectedInGroup = _selectedExtraIds.intersection(groupIds);

          if (!selected &&
              !singleSelection &&
              selectedInGroup.length >= group.maxSelecoes) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    'Você pode escolher até ${group.maxSelecoes} opções em ${group.nome}.',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            return;
          }

          HapticFeedback.selectionClick();
          _toggleGroupOption(group, option);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: selected ? accentColor : Colors.white,
                  shape: singleSelection ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: singleSelection
                      ? null
                      : BorderRadius.circular(7),
                  border: Border.all(
                    color: selected ? accentColor : const Color(0xFFD8D8D8),
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Icon(
                        singleSelection
                            ? Icons.circle_rounded
                            : Icons.check_rounded,
                        color: onAccentColor,
                        size: singleSelection ? 11 : 17,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  option.nome,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                option.preco == 0
                    ? 'Incluso'
                    : '+ ${_formatPrice(option.preco)}',
                style: TextStyle(
                  color: option.preco == 0 ? mutedColor : priceColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExtraOption(AdicionalProduto adicional) {
    final selected = _selectedExtraIds.contains(adicional.id);

    return Semantics(
      button: true,
      selected: selected,
      label: adicional.nome,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: 0.14)
              : surfaceSoftColor,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: selected ? accentColor : borderColor,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.18),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(17),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              _toggleExtra(adicional);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 27,
                    height: 27,
                    decoration: BoxDecoration(
                      gradient: selected
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [accentColor, accentLightColor],
                            )
                          : null,
                      color: selected ? null : surfaceColor,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: selected
                            ? accentDarkColor.withValues(alpha: 0.25)
                            : borderColor,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            color: onAccentColor,
                            size: 18,
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      adicional.nome,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: selected
                            ? FontWeight.w900
                            : FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    adicional.preco == 0
                        ? 'Incluso'
                        : '+ ${_formatPrice(adicional.preco)}',
                    style: TextStyle(
                      color: adicional.preco == 0 ? mutedColor : priceColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildObservationSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Alguma observação?',
          style: TextStyle(
            color: textColor,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Exemplo: retirar cebola ou colocar o molho separado',
          style: TextStyle(color: mutedColor, fontSize: 14),
        ),
        const SizedBox(height: 13),
        TextField(
          controller: _observationController,
          maxLines: 4,
          maxLength: 150,
          style: const TextStyle(
            color: Color(0xFF101820),
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: 'Digite uma observação para o restaurante',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFFDCE3E6)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFFDCE3E6)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(color: accentColor, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuantitySection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: surfaceSoftColor,
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quantidade',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Escolha quantos itens deseja',
                  style: TextStyle(
                    color: mutedColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          _buildQuantityButton(
            icon: Icons.remove_rounded,
            onPressed: _quantity > 1 ? _decreaseQuantity : null,
          ),
          Container(
            width: 52,
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: surfaceSoftColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              '$_quantity',
              style: TextStyle(
                color: primaryColor,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          _buildQuantityButton(
            icon: Icons.add_rounded,
            onPressed: _increaseQuantity,
          ),
        ],
      ),
    );
  }

  Widget _buildQuantityButton({
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final enabled = onPressed != null;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onPressed();
                }
              : null,
          child: Ink(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: enabled
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [accentColor, accentLightColor],
                    )
                  : null,
              color: enabled ? null : const Color(0xFFE7ECEC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: enabled
                    ? accentDarkColor.withValues(alpha: 0.20)
                    : const Color(0xFFD5DEDE),
              ),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              color: enabled ? onAccentColor : const Color(0xFF9DA8AE),
              size: 22,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomButton() {
    final updating = widget.itemInicial != null;
    final canAdd = _configurationValid;
    final missingGroups = _missingRequiredGroups;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 13, 18, 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          border: const Border(top: BorderSide(color: borderColor)),
          boxShadow: [
            BoxShadow(
              color: primaryColor.withValues(alpha: 0.10),
              blurRadius: 22,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            gradient: canAdd
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [accentColor, accentLightColor],
                  )
                : null,
            color: canAdd ? null : const Color(0xFFE2E2E2),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: canAdd
                  ? accentColor.withValues(alpha: 0.48)
                  : const Color(0xFFD2D2D2),
            ),
            boxShadow: canAdd
                ? [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.30),
                      blurRadius: 20,
                      offset: const Offset(0, 9),
                    ),
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.13),
                      blurRadius: 13,
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: canAdd
                  ? () {
                      HapticFeedback.mediumImpact();
                      _addToCart();
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: onAccentColor.withValues(
                          alpha: canAdd ? 0.10 : 0.06,
                        ),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Text(
                        '$_quantity',
                        style: TextStyle(
                          color: canAdd ? onAccentColor : mutedColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            canAdd
                                ? updating
                                      ? 'Atualizar carrinho'
                                      : 'Adicionar ao carrinho'
                                : 'Complete as opções obrigatórias',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: canAdd ? onAccentColor : mutedColor,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            canAdd
                                ? updating
                                      ? 'Salvar personalização'
                                      : 'Confirmar este item'
                                : '$missingGroups grupo${missingGroups == 1 ? '' : 's'} pendente${missingGroups == 1 ? '' : 's'}',
                            style: TextStyle(
                              color: canAdd
                                  ? onAccentColor.withValues(alpha: 0.66)
                                  : mutedColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatPrice(_totalPrice),
                      style: TextStyle(
                        color: canAdd ? onAccentColor : mutedColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: canAdd ? onAccentColor : mutedColor,
                      size: 20,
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
}
