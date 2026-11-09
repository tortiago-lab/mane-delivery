import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/product_image_url.dart';

class PromoBanner extends StatefulWidget {
  final Widget fallback;

  const PromoBanner({super.key, required this.fallback});

  @override
  State<PromoBanner> createState() => _PromoBannerState();
}

class _PromoBannerState extends State<PromoBanner> {
  final PageController _pageController = PageController();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _bannersStream =
      FirebaseFirestore.instance.collection('admin_banners').snapshots();

  Timer? _timer;

  int _currentPage = 0;
  int _configuredItemCount = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _configureTimer(int itemCount) {
    if (_configuredItemCount == itemCount && _timer != null) {
      return;
    }

    _timer?.cancel();
    _configuredItemCount = itemCount;

    if (itemCount <= 1) {
      return;
    }

    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_pageController.hasClients) {
        return;
      }

      final nextPage = (_currentPage + 1) % itemCount;

      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _bannersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return widget.fallback;
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return _buildLoadingBanner();
        }

        final documents =
            snapshot.data?.docs ??
            <QueryDocumentSnapshot<Map<String, dynamic>>>[];

        final banners =
            documents
                .map(_PromoItem.fromDocument)
                .where((banner) => banner.active && banner.imageUrl.isNotEmpty)
                .toList()
              ..sort((first, second) {
                return first.order.compareTo(second.order);
              });

        final visibleBanners = banners.take(5).toList();

        if (visibleBanners.isEmpty) {
          _timer?.cancel();
          _configuredItemCount = 0;

          return widget.fallback;
        }

        if (_currentPage >= visibleBanners.length) {
          _currentPage = 0;
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }

          _configureTimer(visibleBanners.length);
        });

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500),
            child: Container(
              margin: const EdgeInsets.fromLTRB(18, 18, 18, 7),
              decoration: BoxDecoration(
                color: const Color(0xFF101113),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0xFFE8E8E8)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 22,
                    offset: const Offset(0, 9),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Altura é calculada pela largura, inclusive no celular.
                  // Os banners do painel são horizontais: 1600 x 500.
                  // A imagem usa contain: nenhum texto é cortado.
                  final bannerWidth = constraints.maxWidth;
                  final bannerHeight = bannerWidth / 3.2;
                  final pixels = imageDecodeWidth(
                    bannerWidth,
                    MediaQuery.devicePixelRatioOf(context),
                  );
                  return SizedBox(
                    width: double.infinity,
                    height: bannerHeight,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: visibleBanners.length,
                        onPageChanged: (page) {
                          if (!mounted) {
                            return;
                          }

                          setState(() {
                            _currentPage = page;
                          });
                        },
                        itemBuilder: (context, index) {
                          final banner = visibleBanners[index];

                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                productImageUrl(
                                  banner.imageUrl,
                                  maximumWidth: pixels,
                                ),
                                cacheWidth: pixels,
                                width: double.infinity,
                                height: double.infinity,

                                // Mostra a imagem completa.
                                // Não corta e não distorce.
                                fit: BoxFit.contain,

                                alignment: Alignment.center,
                                filterQuality: FilterQuality.medium,
                                gaplessPlayback: true,
                                loadingBuilder:
                                    (context, child, loadingProgress) {
                                      if (loadingProgress == null) {
                                        return child;
                                      }

                                      return const ColoredBox(
                                        color: Color(0xFFFFF7F2),
                                        child: Center(
                                          child: CircularProgressIndicator(),
                                        ),
                                      );
                                    },
                                errorBuilder: (context, error, stackTrace) {
                                  return const ColoredBox(
                                    color: Color(0xFFFFF7F2),
                                    child: Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: Color(0xFF78635C),
                                        size: 42,
                                      ),
                                    ),
                                  );
                                },
                              ),

                              if (visibleBanners.length > 1)
                                Positioned(
                                  right: 16,
                                  bottom: 13,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.42,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: List.generate(
                                        visibleBanners.length,
                                        (dotIndex) {
                                          final selected =
                                              dotIndex == _currentPage;

                                          return AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 200,
                                            ),
                                            width: selected ? 20 : 7,
                                            height: 7,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? Colors.white
                                                  : Colors.white.withValues(
                                                      alpha: 0.48,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadingBanner() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1500),
        child: Container(
          height: 260,
          margin: const EdgeInsets.fromLTRB(18, 18, 18, 7),
          decoration: BoxDecoration(
            color: const Color(0xFF101113),
            borderRadius: BorderRadius.circular(26),
          ),
          child: const Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}

class _PromoItem {
  final String imageUrl;
  final bool active;
  final int order;

  const _PromoItem({
    required this.imageUrl,
    required this.active,
    required this.order,
  });

  factory _PromoItem.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    return _PromoItem(
      imageUrl: data['imageUrl']?.toString().trim() ?? '',
      active: data['active'] is bool ? data['active'] as bool : true,
      order: data['order'] is num ? (data['order'] as num).toInt() : 0,
    );
  }
}
