import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/product_image_url.dart';
import '../../theme/restaurant_menu_branding.dart';

const Color _surfaceColor = Color(0xFFFFFFFF);
const Color _borderColor = Color(0xFFE8E8E8);
const Color _textColor = Color(0xFF1B1B1B);

class RestaurantHeader extends StatelessWidget {
  final String restaurantName;
  final String subtitle;
  final RestaurantMenuBranding branding;

  // Banner/capa horizontal do restaurante.
  final String imageUrl;

  // Logo redonda independente do banner.
  final String logoUrl;

  final bool isFavorite;
  final VoidCallback onFavoritePressed;
  final VoidCallback onSharePressed;

  const RestaurantHeader({
    super.key,
    required this.restaurantName,
    this.subtitle = '',
    this.branding = RestaurantMenuBranding.defaults,
    required this.imageUrl,
    this.logoUrl = '',
    required this.isFavorite,
    required this.onFavoritePressed,
    required this.onSharePressed,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor = branding.color;
    final onAccentColor = branding.onColor;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final topPadding = MediaQuery.paddingOf(context).top;
    // Altura visível da capa além da barra de navegação.
    // Mantém espaço para a logo e o nome sem sobrepor os botões.
    final collapsedTitleHeight =
        MediaQuery.textScalerOf(context).scale(16.5) * 1.15;
    final toolbarHeight = collapsedTitleHeight + 16 > kToolbarHeight
        ? collapsedTitleHeight + 16
        : kToolbarHeight;
    final extraTitleSpace = (collapsedTitleHeight - 16.5 * 1.15)
        .clamp(0, 100)
        .toDouble();
    final coverHeight =
        (screenWidth < 600
            ? 160.0
            : screenWidth < 1024
            ? 180.0
            : 220.0) +
        extraTitleSpace;
    final collapsedHeight = topPadding + toolbarHeight;
    final expandedHeight = collapsedHeight + coverHeight;

    return SliverAppBar(
      expandedHeight: expandedHeight - topPadding,
      toolbarHeight: toolbarHeight,
      pinned: true,
      stretch: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: _surfaceColor,
      surfaceTintColor: _surfaceColor,
      foregroundColor: _textColor,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      leadingWidth: 66,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12, top: 7, bottom: 7),
        child: _HeaderButton(
          tooltip: 'Voltar',
          icon: Icons.arrow_back_rounded,
          onPressed: () => Navigator.pop(context),
        ),
      ),
      actions: [
        _HeaderButton(
          tooltip: 'Compartilhar',
          icon: Icons.ios_share_rounded,
          onPressed: onSharePressed,
        ),
        const SizedBox(width: 8),
        _HeaderButton(
          tooltip: isFavorite
              ? 'Remover dos favoritos'
              : 'Adicionar aos favoritos',
          icon: isFavorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          iconColor: isFavorite
              ? (branding.configured ? branding.inkColor : accentColor)
              : _textColor,
          onPressed: onFavoritePressed,
        ),
        const SizedBox(width: 12),
      ],
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final available = expandedHeight - collapsedHeight;
          final expansion = available <= 0
              ? 0.0
              : ((constraints.maxHeight - collapsedHeight) / available).clamp(
                  0.0,
                  1.0,
                );
          final collapsedProgress = 1.0 - expansion;

          final largeLogoSize = screenWidth < 600 ? 72.0 : 80.0;
          final smallLogoSize = 38.0;
          final logoSize = _lerp(
            largeLogoSize,
            smallLogoSize,
            collapsedProgress,
          );

          final contentInset = screenWidth > 1280
              ? (screenWidth - 1280) / 2
              : 0.0;
          final expandedLeft = contentInset + 16.0;
          final collapsedLeft = 72.0;
          final logoLeft = _lerp(
            expandedLeft,
            collapsedLeft,
            collapsedProgress,
          );

          final expandedBottom = screenWidth < 600 ? 29.0 : 26.0;
          final collapsedTop = topPadding + (toolbarHeight - smallLogoSize) / 2;
          final expandedTop =
              constraints.maxHeight - expandedBottom - largeLogoSize;
          final logoTop = _lerp(expandedTop, collapsedTop, collapsedProgress);

          final expandedNameLeft = expandedLeft + largeLogoSize + 14;
          final collapsedNameLeft = collapsedLeft + smallLogoSize + 10;
          final nameLeft = _lerp(
            expandedNameLeft,
            collapsedNameLeft,
            collapsedProgress,
          );

          // O grupo cresce para cima conforme nome/categoria e escala do texto.
          final nameBottom = _lerp(
            screenWidth < 600 ? 45.0 : 26.0,
            (toolbarHeight - collapsedTitleHeight) / 2,
            collapsedProgress,
          );

          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: (1.0 - (collapsedProgress * 0.72)).clamp(0.0, 1.0),
                  child: _RestaurantBanner(
                    imageUrl: imageUrl,
                    branding: branding,
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.10 * expansion),
                          Colors.black.withValues(alpha: 0.08 * expansion),
                          Colors.black.withValues(alpha: 0.72 * expansion),
                          _surfaceColor.withValues(alpha: collapsedProgress),
                        ],
                        stops: const [0.0, 0.42, 0.82, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              if (screenWidth >= 600 &&
                  expansion > 0.18 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.3)
                Positioned(
                  left: expandedLeft,
                  top: topPadding + 70,
                  child: Opacity(
                    opacity: ((expansion - 0.18) / 0.82).clamp(0.0, 1.0),
                    child: Container(
                      key: const ValueKey('restaurant-menu-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 18,
                            offset: const Offset(0, 7),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.restaurant_menu_rounded,
                            color: onAccentColor,
                            size: 14,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'CARDÁPIO',
                            style: TextStyle(
                              color: onAccentColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.9,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: logoLeft,
                top: logoTop,
                child: _FrozenRestaurantLogo(
                  imageUrl: logoUrl.trim().isEmpty ? imageUrl : logoUrl,
                  branding: branding,
                  size: logoSize,
                  compact: collapsedProgress > 0.55,
                ),
              ),
              Positioned(
                left: nameLeft,
                right: _lerp(contentInset + 16, 126, collapsedProgress),
                bottom: nameBottom,
                child: IgnorePointer(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        restaurantName,
                        maxLines: collapsedProgress > 0.25 ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: collapsedProgress > 0.52
                              ? _textColor
                              : Colors.white,
                          fontSize: _lerp(
                            screenWidth < 600 ? 20.0 : 24.0,
                            16.5,
                            collapsedProgress,
                          ),
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.45,
                          shadows: collapsedProgress > 0.52
                              ? null
                              : [
                                  Shadow(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    blurRadius: 14,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                        ),
                      ),
                      if (screenWidth >= 600 && expansion > 0.40) ...[
                        const SizedBox(height: 6),
                        Opacity(
                          opacity: ((expansion - 0.40) / 0.60).clamp(0.0, 1.0),
                          child: Text(
                            subtitle.trim().isNotEmpty
                                ? subtitle
                                : 'Peça seus favoritos com rapidez e segurança.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.90),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withValues(alpha: 0.50),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 3,
                child: ColoredBox(color: accentColor),
              ),
            ],
          );
        },
      ),
    );
  }
}

double _lerp(double a, double b, double t) {
  return a + ((b - a) * t);
}

class _RestaurantBanner extends StatelessWidget {
  final String imageUrl;
  final RestaurantMenuBranding branding;

  const _RestaurantBanner({required this.imageUrl, required this.branding});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: branding.configured
              ? [
                  Color.lerp(branding.color, Colors.white, 0.25)!,
                  branding.color,
                  const Color(0xFF1C1C1C),
                ]
              : const [Color(0xFFFFD95A), Color(0xFFFFC400), Color(0xFF1C1C1C)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -20,
            bottom: -28,
            child: Icon(
              Icons.restaurant_rounded,
              color: Colors.white.withValues(alpha: 0.12),
              size: 180,
            ),
          ),
        ],
      ),
    );

    if (imageUrl.trim().isEmpty) {
      return placeholder;
    }

    final pixels = imageDecodeWidth(
      MediaQuery.sizeOf(context).width,
      MediaQuery.devicePixelRatioOf(context),
    );
    return Image.network(
      productImageUrl(imageUrl, maximumWidth: pixels),
      cacheWidth: pixels,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => placeholder,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) {
          return child;
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            placeholder,
            const Center(
              child: SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FrozenRestaurantLogo extends StatelessWidget {
  final String imageUrl;
  final double size;
  final bool compact;
  final RestaurantMenuBranding branding;

  const _FrozenRestaurantLogo({
    required this.imageUrl,
    required this.size,
    required this.compact,
    required this.branding,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.15),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: _borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: compact ? 6 : 16,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: _RestaurantLogoImage(imageUrl: imageUrl, branding: branding),
    );
  }
}

class _RestaurantLogoImage extends StatelessWidget {
  final String imageUrl;
  final RestaurantMenuBranding branding;

  const _RestaurantLogoImage({required this.imageUrl, required this.branding});

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Color(0xFFF7F7F7),
      child: Center(
        child: Icon(
          Icons.restaurant_rounded,
          color: branding.configured ? branding.inkColor : branding.color,
          size: 28,
        ),
      ),
    );

    if (imageUrl.trim().isEmpty) {
      return placeholder;
    }

    final pixels = imageDecodeWidth(80, MediaQuery.devicePixelRatioOf(context));
    return Image.network(
      productImageUrl(imageUrl, maximumWidth: pixels),
      cacheWidth: pixels,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => placeholder,
    );
  }
}

class _HeaderButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color iconColor;

  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconColor = _textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ClipOval(
        child: Material(
          color: Colors.white,
          shape: CircleBorder(
            side: BorderSide(color: _borderColor.withValues(alpha: 0.95)),
          ),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(icon, color: iconColor, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}
