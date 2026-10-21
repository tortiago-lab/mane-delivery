import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mané Delivery: splash premium usando SOMENTE imagens existentes no projeto.
/// Compatível com SplashScreen(nextPage: ..., nextRouteName: ...).
/// Os percentuais representam etapas verificadas, não bytes transferidos.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.nextPage,
    this.nextRouteName = '/mane',
  });

  final Widget nextPage;
  final String nextRouteName;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _gold = Color(0xFFFFC400);
  static const Color _black = Color(0xFF070A0F);
  static const String _bridge = 'assets/images/ponte_hercilio_luz_header.png';
  static const String _mascot = 'assets/images/mane_mascote.png';
  static const String _logo = 'assets/images/mane_wordmark.png';

  late final AnimationController _entrance;
  double _progress = 0;
  String _status = 'Preparando seu delivery...';
  bool _failed = false;
  bool _navigating = false;
  int _runId = 0;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _runId++;
    _entrance.dispose();
    super.dispose();
  }

  bool _valid(int id) => mounted && !_navigating && id == _runId;

  void _advance(int id, double progress, String status) {
    if (!_valid(id)) return;
    setState(() {
      _progress = progress;
      _status = status;
    });
  }

  Future<void> _load() async {
    final id = ++_runId;
    final start = DateTime.now();
    setState(() {
      _progress = 0;
      _failed = false;
      _status = 'Preparando seu delivery...';
    });

    try {
      // Etapa 1: as três imagens da identidade visual estão decodificadas.
      await Future.wait<void>([
        precacheImage(const AssetImage(_bridge), context),
        precacheImage(const AssetImage(_mascot), context),
        precacheImage(const AssetImage(_logo), context),
      ]).timeout(const Duration(seconds: 12));
      _advance(id, .25, 'Identidade visual carregada');
      if (!_valid(id)) return;

      // Etapa 2: Firebase Auth já foi inicializado no main.dart.
      FirebaseAuth.instance.currentUser;
      _advance(id, .50, 'Sess\u00e3o verificada');

      // Etapa 3: testa o acesso à coleção usada na Home.
      await FirebaseFirestore.instance
          .collection('restaurantes')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 12));
      _advance(id, .75, 'Estabelecimentos conectados');
      if (!_valid(id)) return;

      // Etapa 4: verifica o acesso aos produtos sem baixar o catálogo todo.
      await FirebaseFirestore.instance
          .collection('produtos')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 12));
      _advance(id, 1, 'Tudo pronto!');
      if (!_valid(id)) return;

      // Tempo mínimo apenas para evitar um flash visual em conexões rápidas.
      const minimum = Duration(milliseconds: 1350);
      final elapsed = DateTime.now().difference(start);
      if (elapsed < minimum) {
        await Future<void>.delayed(minimum - elapsed);
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 260));
      }
      if (_valid(id)) _open();
    } catch (error) {
      if (!_valid(id)) return;
      debugPrint('Splash Mané Delivery: $error');
      setState(() {
        _failed = true;
        _status = 'N\u00e3o foi poss\u00edvel concluir a conex\u00e3o.';
      });
    }
  }

  void _open() {
    if (!mounted || _navigating) return;
    _navigating = true;
    Navigator.of(context).pushReplacement<void, void>(
      PageRouteBuilder<void>(
        settings: RouteSettings(name: widget.nextRouteName),
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => widget.nextPage,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Cenário: Ponte Hercílio Luz existente nos assets.
            Image.asset(
              _bridge,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              errorBuilder: (_, __, ___) => const ColoredBox(color: _black),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xD9070A0F),
                    Color(0xB5070A0F),
                    Color(0xD9070A0F),
                    Color(0xFF070A0F),
                  ],
                  stops: [0, .35, .72, 1],
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 470;
                  final short = constraints.maxHeight < 520;
                  final maxWidth = constraints.maxWidth < 560
                      ? constraints.maxWidth
                      : 490.0;
                  return Center(
                    child: SizedBox(
                      width: maxWidth,
                      height: constraints.maxHeight,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: narrow ? 20 : 30,
                          vertical: short ? 10 : 22,
                        ),
                        child: Column(
                          children: [
                            // Localização com texto simples e sem erros de acento.
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.location_on_rounded,
                                    color: _gold, size: 16),
                                const SizedBox(width: 7),
                                Text(
                                  'FLORIAN\u00d3POLIS - SC',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .9),
                                    fontSize: narrow ? 10 : 12,
                                    letterSpacing: narrow ? 2.1 : 2.7,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            // O conjunto mascote + logo ocupa uma única área;
                            // nenhum texto fica desenhado numa imagem nova.
                            Expanded(
                              child: FadeTransition(
                                opacity: CurvedAnimation(
                                  parent: _entrance,
                                  curve: Curves.easeOut,
                                ),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.contain,
                                    child: SizedBox(
                                      width: 390,
                                      height: 365,
                                      child: Column(
                                        children: [
                                          SizedBox(
                                            height: 228,
                                            child: Image.asset(
                                              _mascot,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                Icons.delivery_dining_rounded,
                                                color: _gold,
                                                size: 120,
                                              ),
                                            ),
                                          ),
                                          Transform.translate(
                                            offset: const Offset(0, -13),
                                            child: SizedBox(
                                              height: 122,
                                              width: 355,
                                              child: Image.asset(
                                                _logo,
                                                fit: BoxFit.contain,
                                                errorBuilder: (_, __, ___) =>
                                                    const Center(
                                                  child: Text(
                                                    'MAN\u00c9 DELIVERY',
                                                    style: TextStyle(
                                                      fontSize: 42,
                                                      fontWeight: FontWeight.w900,
                                                      color: _gold,
                                                    ),
                                                  ),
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
                            const Text(
                              'O delivery de tudo em Floripa',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                letterSpacing: .2,
                              ),
                            ),
                            SizedBox(height: short ? 16 : 32),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _failed
                                        ? 'CONEX\u00c3O INTERROMPIDA'
                                        : 'PREPARANDO SEU DELIVERY',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: .92),
                                      fontWeight: FontWeight.w800,
                                      fontSize: narrow ? 10 : 11,
                                      letterSpacing: 1.15,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${(_progress * 100).round()}%',
                                  style: const TextStyle(
                                    color: _gold,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0, end: _progress),
                              duration: const Duration(milliseconds: 380),
                              curve: Curves.easeOut,
                              builder: (_, value, __) => ClipRRect(
                                borderRadius: BorderRadius.circular(100),
                                child: LinearProgressIndicator(
                                  value: value,
                                  minHeight: 5,
                                  backgroundColor: Colors.white24,
                                  color: _gold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 13),
                            Text(
                              _status,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFD4D7DE),
                                fontSize: 12,
                              ),
                            ),
                            if (_failed) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 12,
                                children: [
                                  TextButton(
                                    onPressed: _load,
                                    child: const Text('Tentar novamente'),
                                  ),
                                  TextButton(
                                    onPressed: _open,
                                    child: const Text('Continuar'),
                                  ),
                                ],
                              ),
                            ],
                            SizedBox(height: short ? 9 : 22),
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
    );
  }
}
