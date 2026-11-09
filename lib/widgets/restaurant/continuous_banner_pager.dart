import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

/// Repeats logical banners on consecutive physical pages. Wrapping from the
/// last banner to the first therefore remains a forward slide, never a rewind.
class ContinuousBannerPager extends StatefulWidget {
  const ContinuousBannerPager({
    super.key,
    required this.count,
    required this.itemBuilder,
    required this.onIndexChanged,
    this.autoPlay = true,
    this.interval = const Duration(milliseconds: 2500),
  }) : assert(count > 0);

  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final ValueChanged<int> onIndexChanged;
  final bool autoPlay;
  final Duration interval;

  @override
  State<ContinuousBannerPager> createState() => ContinuousBannerPagerState();
}

class ContinuousBannerPagerState extends State<ContinuousBannerPager>
    with WidgetsBindingObserver {
  late final PageController _controller;
  Timer? _timer;
  bool _moving = false, _dragging = false, _foreground = true;

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: widget.count * 10000);
    WidgetsBinding.instance.addObserver(this);
    _restart();
  }

  @override
  void didUpdateWidget(covariant ContinuousBannerPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.count != widget.count ||
        oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.interval != widget.interval) {
      _restart();
    }
  }

  void _restart() {
    _timer?.cancel();
    if (widget.count < 2 || !widget.autoPlay || _dragging || !_foreground) {
      return;
    }
    _timer = Timer.periodic(widget.interval, (_) => next());
  }

  Future<void> next() => _move(1);
  Future<void> previous() => _move(-1);

  Future<void> _move(int direction) async {
    if (!mounted ||
        !_controller.hasClients ||
        _moving ||
        _dragging ||
        widget.count < 2) {
      return;
    }
    final target =
        (_controller.page?.round() ?? _controller.initialPage) + direction;
    if (target < 0) return;
    _moving = true;
    _timer?.cancel();
    try {
      await _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    } finally {
      _moving = false;
      if (mounted) _restart();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth != 0) return false;
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _dragging = true;
            _timer?.cancel();
          } else if (notification is ScrollEndNotification && _dragging) {
            _dragging = false;
            _restart();
          }
          return false;
        },
        child: PageView.builder(
          controller: _controller,
          physics: widget.count > 1
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          onPageChanged: (page) => widget.onIndexChanged(page % widget.count),
          itemBuilder: (context, page) =>
              widget.itemBuilder(context, page % widget.count),
        ),
      );
}

/// Only the dots listen to page changes; the catalog stays outside the rebuild.
class BannerPageIndicator extends StatelessWidget {
  const BannerPageIndicator({
    super.key,
    required this.page,
    required this.count,
    required this.color,
  });
  final ValueListenable<int> page;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: page,
    builder: (context, current, _) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        count,
        (index) => AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: count > 0 && index == current % count ? 24 : 7,
          height: 7,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: count > 0 && index == current % count
                ? color
                : const Color(0xFFD9D9D9),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      ),
    ),
  );
}
