import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'screens/checkout/infinitepay_return_screen.dart';
import 'screens/orders/orders_screen.dart';
import 'providers/restaurant_provider.dart';
import 'screens/main/main_screen.dart';
import 'screens/restaurant/restaurant_details_screen.dart';
import 'screens/splash/splash_screen.dart';

// Identidade visual oficial do Mané Delivery.
const Color _primaryColor = Color(0xFFFFC400);
const Color _primaryDarkColor = Color(0xFF1C1C1C);

const Color _accentColor = Color(0xFFFFB800);

const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _surfaceColor = Colors.white;

const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    usePathUrlStrategy();
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await _signInAnonymously();

  runApp(
    ChangeNotifierProvider(
      create: (_) => RestaurantProvider(),
      child: const MyApp(),
    ),
  );
}

Future<void> _signInAnonymously() async {
  final auth = FirebaseAuth.instance;

  if (auth.currentUser != null) {
    return;
  }

  try {
    await auth.signInAnonymously();
  } on FirebaseAuthException catch (error) {
    debugPrint(
      'Não foi possível realizar a autenticação anônima: '
      '${error.code}',
    );
  } catch (error) {
    debugPrint(
      'Erro inesperado durante a autenticação anônima: '
      '$error',
    );
  }
}

String? _restaurantIdFromRouteName(String? routeName) {
  final uri = Uri.tryParse(routeName ?? '');

  if (uri == null ||
      uri.pathSegments.length != 2 ||
      uri.pathSegments.first != 'restaurante') {
    return null;
  }

  final restaurantId = uri.pathSegments.last.trim();

  return restaurantId.isEmpty ? null : restaurantId;
}

Route<dynamic> _buildSplashRoute({
  Widget nextPage = const MainScreen(),
  String nextRouteName = '/mane',
}) {
  return MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/splash'),
    builder: (context) => SplashScreen(
      nextPage: nextPage,
      nextRouteName: nextRouteName,
    ),
  );
}

Route<dynamic> _buildRootRoute({
  RouteSettings settings = const RouteSettings(name: '/'),
}) {
  return MaterialPageRoute<void>(
    settings: settings,
    builder: (context) => const MainScreen(),
  );
}

Route<dynamic> _buildMainRoute() {
  return MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/mane'),
    builder: (context) => const MainScreen(),
  );
}

Route<dynamic>? _generateAppRoute(RouteSettings settings) {
  final routeName = settings.name ?? '/';
  final uri = Uri.tryParse(routeName);

  if (uri == null || uri.path == '/') {
    return _buildRootRoute(settings: const RouteSettings(name: '/'));
  }

  if (uri.path == '/mane') {
    return _buildMainRoute();
  }

  if (uri.path == '/pagamento-retorno') {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => InfinitePayReturnScreen(
        orderId: infinitePayReturnOrderId(routeName)),
    );
  }
  if (uri.path == '/meus-pedidos') {
    return MaterialPageRoute<void>(settings: settings,
      builder: (_) => const OrdersScreen());
  }

  final restaurantId = _restaurantIdFromRouteName(routeName);

  if (restaurantId == null) {
    return null;
  }

  final routeData = settings.arguments is RestaurantDetailsRouteData
      ? settings.arguments as RestaurantDetailsRouteData
      : null;

  return MaterialPageRoute<void>(
    settings: RouteSettings(
      name: '/restaurante/${Uri.encodeComponent(restaurantId)}',
      arguments: routeData,
    ),
    builder: (context) {
      return _RestaurantRouteScreen(
        restaurantId: restaurantId,
        initialData: routeData,
      );
    },
  );
}

List<Route<dynamic>> _generateInitialRoutes(String initialRouteName) {
  final uri = Uri.tryParse(initialRouteName);
  if (uri?.path == '/pagamento-retorno' || uri?.path == '/meus-pedidos') {
    return [_buildMainRoute(),
      _generateAppRoute(RouteSettings(name: initialRouteName))!];
  }

  // Sempre exibe a abertura em uma NOVA visita/atualização do navegador,
  // independentemente do tamanho da tela ou da rota atual (/ ou /mane).
  // Durante a navegação normal dentro do app, a splash não reaparece.
  final restaurantId = _restaurantIdFromRouteName(initialRouteName);

  if (restaurantId != null) {
    // Preserva os links diretos compartilhados dos restaurantes.
    // A splash aparece antes, e o usuário chega no restaurante correto.
    return [
      // A Home fica sob o restaurante para o botão Voltar funcionar.
      _buildMainRoute(),
      _buildSplashRoute(
        nextPage: _RestaurantRouteScreen(
          restaurantId: restaurantId,
          initialData: null,
        ),
        nextRouteName:
            '/restaurante/${Uri.encodeComponent(restaurantId)}',
      ),
    ];
  }

  return [_buildSplashRoute()];
}

class _RestaurantRouteScreen extends StatefulWidget {
  final String restaurantId;
  final RestaurantDetailsRouteData? initialData;

  const _RestaurantRouteScreen({
    required this.restaurantId,
    required this.initialData,
  });

  @override
  State<_RestaurantRouteScreen> createState() {
    return _RestaurantRouteScreenState();
  }
}

class _RestaurantRouteScreenState extends State<_RestaurantRouteScreen> {
  late final Future<DocumentSnapshot<Map<String, dynamic>>> _restaurantFuture;

  @override
  void initState() {
    super.initState();

    _restaurantFuture = FirebaseFirestore.instance
        .collection('restaurantes')
        .doc(widget.restaurantId)
        .get();
  }

  Widget _buildRestaurant(RestaurantDetailsRouteData data) {
    return RestaurantDetailsScreen(
      restaurantId: widget.restaurantId,
      restaurantName: data.restaurantName,
      imageUrl: data.imageUrl,
      category: data.category,
      rating: data.rating,
      deliveryTime: data.deliveryTime,
      deliveryFee: data.deliveryFee,
    );
  }

  String _textValue(Map<String, dynamic> data, String field, String fallback) {
    final value = data[field]?.toString().trim() ?? '';

    return value.isEmpty ? fallback : value;
  }

  double _numberValue(
    Map<String, dynamic> data,
    String field,
    double fallback,
  ) {
    final value = data[field];

    if (value is num) {
      return value.toDouble();
    }

    return fallback;
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(title: const Text('Mané Delivery')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: _primaryColor, size: 64),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _mutedColor,
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(
                      context,
                    ).pushNamedAndRemoveUntil('/', (route) => false);
                  },
                  icon: const Icon(Icons.home_rounded),
                  label: const Text('Voltar ao início'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initialData = widget.initialData;

    if (initialData != null) {
      return _buildRestaurant(initialData);
    }

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: _restaurantFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: _backgroundColor,
            body: Center(
              child: CircularProgressIndicator(color: _primaryColor),
            ),
          );
        }

        if (snapshot.hasError) {
          return _buildMessage(
            icon: Icons.cloud_off_rounded,
            title: 'Não foi possível abrir o restaurante',
            subtitle: 'Verifique sua conexão e tente novamente.',
          );
        }

        final document = snapshot.data;

        if (document == null || !document.exists) {
          return _buildMessage(
            icon: Icons.storefront_rounded,
            title: 'Restaurante não encontrado',
            subtitle:
                'Este link pode estar incorreto ou o restaurante não está mais disponível.',
          );
        }

        final data = document.data() ?? <String, dynamic>{};

        return _buildRestaurant(
          RestaurantDetailsRouteData(
            restaurantName: _textValue(data, 'restaurantName', 'Restaurante'),
            imageUrl: _textValue(data, 'imageUrl', ''),
            category: _textValue(data, 'category', 'Restaurante'),
            rating: _numberValue(data, 'rating', 5),
            deliveryTime: _textValue(data, 'estimatedTime', '30-45 min'),
            deliveryFee: _numberValue(data, 'deliveryFee', 0),
          ),
        );
      },
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: _primaryColor,
          brightness: Brightness.light,
        ).copyWith(
          primary: _primaryColor,
          onPrimary: _primaryDarkColor,

          primaryContainer: const Color(0xFFFFF1B5),
          onPrimaryContainer: _primaryDarkColor,

          secondary: _primaryDarkColor,
          onSecondary: Colors.white,

          secondaryContainer: const Color(0xFFF4F4F4),
          onSecondaryContainer: _primaryDarkColor,

          tertiary: _accentColor,
          onTertiary: _primaryDarkColor,

          surface: _surfaceColor,
          onSurface: _textColor,

          outline: _borderColor,
          outlineVariant: const Color(0xFFF1F1F1),

          error: const Color(0xFFB42318),
          onError: Colors.white,
        );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mané Delivery',
      onGenerateRoute: _generateAppRoute,
      onGenerateInitialRoutes: _generateInitialRoutes,
      onUnknownRoute: (settings) {
        return _buildRootRoute();
      },
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: _backgroundColor,
        dividerColor: _borderColor,

        cardTheme: CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _borderColor),
          ),
        ),

        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: _primaryDarkColor,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: _primaryDarkColor,
            fontSize: 21,
            fontWeight: FontWeight.w900,
          ),
          iconTheme: IconThemeData(color: _primaryDarkColor),
        ),

        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _primaryColor,
            foregroundColor: _primaryDarkColor,
            disabledBackgroundColor: _mutedColor.withValues(alpha: 0.45),
            disabledForegroundColor: Color(0xFF8A8A8A),
            minimumSize: const Size(0, 54),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),

        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryColor,
            foregroundColor: _primaryDarkColor,
            elevation: 0,
            minimumSize: const Size(0, 54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),

        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _primaryDarkColor,
            side: const BorderSide(color: _borderColor, width: 1.2),
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),

        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: Color(0xFFC18400),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),

        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: _primaryColor,
          foregroundColor: _primaryDarkColor,
          elevation: 3,
          focusElevation: 4,
          hoverElevation: 5,
        ),

        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: _primaryColor,
          linearTrackColor: Color(0xFFFFF0B0),
          circularTrackColor: Color(0xFFFFF0B0),
        ),

        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: Colors.white,
          selectedItemColor: _accentColor,
          unselectedItemColor: _mutedColor,
          selectedLabelStyle: TextStyle(fontWeight: FontWeight.w900),
          unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w600),
          type: BottomNavigationBarType.fixed,
          elevation: 10,
        ),

        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: _primaryColor,
          elevation: 8,
          height: 72,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                color: _primaryDarkColor,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              );
            }

            return const TextStyle(
              color: _mutedColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const IconThemeData(color: _primaryDarkColor, size: 26);
            }

            return const IconThemeData(color: _mutedColor, size: 25);
          }),
        ),

        inputDecorationTheme: InputDecorationThemeData(
          filled: true,
          fillColor: Colors.white,
          labelStyle: const TextStyle(
            color: _mutedColor,
            fontWeight: FontWeight.w600,
          ),
          hintStyle: const TextStyle(color: Color(0xFF8A8D91)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 17,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _accentColor, width: 1.7),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFB42318)),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFB42318), width: 1.7),
          ),
        ),

        snackBarTheme: SnackBarThemeData(
          backgroundColor: _primaryDarkColor,
          contentTextStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
          actionTextColor: _primaryColor,
          behavior: SnackBarBehavior.floating,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),

        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),

        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          modalBackgroundColor: Colors.white,
          modalBarrierColor: Color(0x73000000),
          showDragHandle: false,
        ),

        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: _primaryColor,
          selectionColor: Color(0x55FFC400),
          selectionHandleColor: _primaryColor,
        ),
      ),
    );
  }
}
