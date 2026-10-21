import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/restaurant.dart';
import '../services/location_service.dart';

class RestaurantProvider extends ChangeNotifier {
  RestaurantProvider({
    FirebaseFirestore? firestore,
    LocationService? locationService,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _locationService = locationService ?? const LocationService() {
    _listenToRestaurants();

    // Tenta recuperar uma localização já autorizada anteriormente.
    // Não abre pedido de permissão automaticamente.
    unawaited(_restoreLastKnownLocation());
  }

  final FirebaseFirestore _firestore;
  final LocationService _locationService;

  static const List<Restaurant> _demoRestaurants = [
    Restaurant(
      id: 'mcdonalds-demo',
      name: "McDonald's",
      image: 'https://images.unsplash.com/photo-1550547660-d9450f859349',
      category: 'Hambúrguer',
      rating: 4.8,
      deliveryTime: '25-35 min',
      deliveryFee: 5.99,
    ),
    Restaurant(
      id: 'burger-king-demo',
      name: 'Burger King',
      image: 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd',
      category: 'Hambúrguer',
      rating: 4.5,
      deliveryTime: '30-40 min',
      deliveryFee: 6.99,
    ),
    Restaurant(
      id: 'pizza-floripa',
      name: 'Pizza Floripa',
      image: 'https://images.unsplash.com/photo-1513104890138-7c749659a591',
      category: 'Pizza',
      rating: 4.7,
      deliveryTime: '40-50 min',
      deliveryFee: 7.99,
      description: 'Pizzas saborosas preparadas com ingredientes selecionados.',
      address: 'Monte Verde, Florianópolis - SC',
    ),
  ];

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _restaurantsSubscription;

  List<Restaurant> _restaurants = List<Restaurant>.from(_demoRestaurants);

  final Map<String, double> _restaurantDistancesKm = <String, double>{};

  CustomerLocation? _customerLocation;

  bool _isLoading = true;
  bool _usingFirebase = false;
  bool _isLoadingLocation = false;

  String? _errorMessage;
  String? _locationErrorMessage;

  List<Restaurant> get restaurants {
    return List<Restaurant>.unmodifiable(_restaurants);
  }

  bool get isLoading => _isLoading;

  bool get usingFirebase => _usingFirebase;

  String? get errorMessage => _errorMessage;

  bool get hasError => _errorMessage != null;

  bool get hasRestaurants => _restaurants.isNotEmpty;

  CustomerLocation? get customerLocation => _customerLocation;

  bool get hasCustomerLocation => _customerLocation != null;

  bool get isLoadingLocation => _isLoadingLocation;

  String? get locationErrorMessage => _locationErrorMessage;

  bool get hasLocationError => _locationErrorMessage != null;

  Map<String, double> get restaurantDistancesKm {
    return Map<String, double>.unmodifiable(_restaurantDistancesKm);
  }

  void _listenToRestaurants() {
    _isLoading = true;
    _errorMessage = null;

    _restaurantsSubscription = _firestore
        .collection('restaurants')
        .snapshots()
        .listen(_receiveRestaurants, onError: _receiveError);
  }

  void _receiveRestaurants(QuerySnapshot<Map<String, dynamic>> snapshot) {
    if (snapshot.docs.isEmpty) {
      _restaurants = List<Restaurant>.from(_demoRestaurants);
      _usingFirebase = false;
      _isLoading = false;
      _errorMessage = null;

      _recalculateRestaurantDistances();
      _sortRestaurants();

      notifyListeners();
      return;
    }

    final loadedRestaurants = snapshot.docs
        .map(
          (document) => Restaurant.fromMap(
            documentId: document.id,
            data: document.data(),
          ),
        )
        .where((restaurant) => restaurant.active)
        .toList();

    _restaurants = loadedRestaurants;
    _usingFirebase = true;
    _isLoading = false;
    _errorMessage = null;

    _recalculateRestaurantDistances();
    _sortRestaurants();

    notifyListeners();
  }

  void _receiveError(Object error) {
    _isLoading = false;
    _usingFirebase = false;

    if (error is FirebaseException && error.code == 'permission-denied') {
      _errorMessage =
          'Sem permissão para carregar os restaurantes do Firebase.';
    } else {
      _errorMessage = 'Não foi possível carregar os restaurantes do Firebase.';
    }

    if (_restaurants.isEmpty) {
      _restaurants = List<Restaurant>.from(_demoRestaurants);
    }

    _recalculateRestaurantDistances();
    _sortRestaurants();

    notifyListeners();
  }

  Future<void> _restoreLastKnownLocation() async {
    final lastKnownLocation = await _locationService.getLastKnownLocation();

    if (lastKnownLocation == null) {
      return;
    }

    _customerLocation = lastKnownLocation;
    _locationErrorMessage = null;

    _recalculateRestaurantDistances();
    _sortRestaurants();

    notifyListeners();
  }

  /// Solicita permissão e obtém a localização atual do cliente.
  ///
  /// Este método deverá ser chamado pela interface quando o cliente
  /// tocar em um botão como "Usar minha localização".
  Future<bool> requestCustomerLocation() async {
    if (_isLoadingLocation) {
      return false;
    }

    _isLoadingLocation = true;
    _locationErrorMessage = null;

    notifyListeners();

    try {
      final location = await _locationService.getCurrentLocation();

      _customerLocation = location;
      _locationErrorMessage = null;

      _recalculateRestaurantDistances();
      _sortRestaurants();

      return true;
    } on LocationFailure catch (error) {
      _locationErrorMessage = error.message;
      return false;
    } catch (_) {
      _locationErrorMessage =
          'Não foi possível obter sua localização neste momento.';
      return false;
    } finally {
      _isLoadingLocation = false;
      notifyListeners();
    }
  }

  /// Remove apenas a localização armazenada durante a sessão atual.
  ///
  /// Não modifica as permissões do navegador ou do aparelho.
  void clearCustomerLocation() {
    _customerLocation = null;
    _locationErrorMessage = null;
    _restaurantDistancesKm.clear();

    _sortRestaurants();

    notifyListeners();
  }

  /// Limpa somente a mensagem de erro de localização.
  void clearLocationError() {
    if (_locationErrorMessage == null) {
      return;
    }

    _locationErrorMessage = null;
    notifyListeners();
  }

  /// Abre as configurações de localização do dispositivo.
  Future<bool> openLocationSettings() {
    return _locationService.openLocationSettings();
  }

  /// Abre as configurações do aplicativo para liberar a permissão.
  Future<bool> openAppSettings() {
    return _locationService.openAppSettings();
  }

  void _recalculateRestaurantDistances() {
    _restaurantDistancesKm.clear();

    final customerLocation = _customerLocation;

    if (customerLocation == null) {
      return;
    }

    for (final restaurant in _restaurants) {
      if (!restaurant.hasLocation) {
        continue;
      }

      final restaurantLatitude = restaurant.latitude;
      final restaurantLongitude = restaurant.longitude;

      if (restaurantLatitude == null || restaurantLongitude == null) {
        continue;
      }

      final distanceInKm = _locationService.calculateDistanceInKm(
        startLatitude: customerLocation.latitude,
        startLongitude: customerLocation.longitude,
        endLatitude: restaurantLatitude,
        endLongitude: restaurantLongitude,
      );

      _restaurantDistancesKm[restaurant.id] = distanceInKm;
    }
  }

  void _sortRestaurants() {
    _restaurants.sort((first, second) {
      // Mantém restaurantes abertos antes dos fechados.
      if (first.isOpen != second.isOpen) {
        return first.isOpen ? -1 : 1;
      }

      // Quando há localização, ordena restaurantes com distância
      // conhecida antes daqueles que ainda não possuem coordenadas.
      if (hasCustomerLocation) {
        final firstDistance = _restaurantDistancesKm[first.id];
        final secondDistance = _restaurantDistancesKm[second.id];

        if (firstDistance != null && secondDistance != null) {
          final distanceComparison = firstDistance.compareTo(secondDistance);

          if (distanceComparison != 0) {
            return distanceComparison;
          }
        } else if (firstDistance != null) {
          return -1;
        } else if (secondDistance != null) {
          return 1;
        }
      }

      return first.name.toLowerCase().compareTo(second.name.toLowerCase());
    });
  }

  Restaurant? findById(String restaurantId) {
    for (final restaurant in _restaurants) {
      if (restaurant.id == restaurantId) {
        return restaurant;
      }
    }

    return null;
  }

  /// Retorna a distância do restaurante em quilômetros.
  ///
  /// Retorna null quando:
  /// - o cliente ainda não autorizou a localização;
  /// - o restaurante ainda não possui coordenadas válidas.
  double? distanceForRestaurant(String restaurantId) {
    return _restaurantDistancesKm[restaurantId];
  }

  /// Retorna a distância já formatada para exibição.
  ///
  /// Exemplos:
  /// - 850 m
  /// - 1,4 km
  String? formattedDistanceForRestaurant(String restaurantId) {
    final distanceInKm = distanceForRestaurant(restaurantId);

    if (distanceInKm == null) {
      return null;
    }

    if (distanceInKm < 1) {
      final distanceInMeters = (distanceInKm * 1000).round();

      return '$distanceInMeters m';
    }

    return '${distanceInKm.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  /// Verifica se o cliente está dentro do raio de entrega.
  ///
  /// Retorna null quando ainda não existem dados suficientes.
  bool? isInsideRestaurantDeliveryRadius(String restaurantId) {
    final restaurant = findById(restaurantId);
    final customerLocation = _customerLocation;

    if (restaurant == null ||
        customerLocation == null ||
        !restaurant.hasLocation) {
      return null;
    }

    final restaurantLatitude = restaurant.latitude;
    final restaurantLongitude = restaurant.longitude;
    final deliveryRadiusKm = restaurant.deliveryRadiusKm;

    if (restaurantLatitude == null ||
        restaurantLongitude == null ||
        deliveryRadiusKm == null ||
        deliveryRadiusKm <= 0) {
      return null;
    }

    return _locationService.isInsideDeliveryRadius(
      customerLatitude: customerLocation.latitude,
      customerLongitude: customerLocation.longitude,
      restaurantLatitude: restaurantLatitude,
      restaurantLongitude: restaurantLongitude,
      deliveryRadiusKm: deliveryRadiusKm,
    );
  }

  List<Restaurant> search(String searchText) {
    final normalizedSearch = searchText.trim().toLowerCase();

    if (normalizedSearch.isEmpty) {
      return restaurants;
    }

    return _restaurants.where((restaurant) {
      final name = restaurant.name.toLowerCase();
      final category = restaurant.category.toLowerCase();
      final neighborhood = restaurant.neighborhood.toLowerCase();
      final cityName = restaurant.cityName.toLowerCase();

      return name.contains(normalizedSearch) ||
          category.contains(normalizedSearch) ||
          neighborhood.contains(normalizedSearch) ||
          cityName.contains(normalizedSearch);
    }).toList();
  }

  Future<void> reloadRestaurants() async {
    await _restaurantsSubscription?.cancel();
    _restaurantsSubscription = null;

    _listenToRestaurants();
    notifyListeners();
  }

  @override
  void dispose() {
    _restaurantsSubscription?.cancel();
    super.dispose();
  }
}
