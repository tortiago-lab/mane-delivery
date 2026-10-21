import 'dart:async';

import 'package:geolocator/geolocator.dart';

enum LocationFailureType {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
  unknown,
}

class LocationFailure implements Exception {
  const LocationFailure({required this.type, required this.message});

  final LocationFailureType type;
  final String message;

  bool get canOpenLocationSettings {
    return type == LocationFailureType.serviceDisabled;
  }

  bool get canOpenAppSettings {
    return type == LocationFailureType.permissionDeniedForever;
  }

  @override
  String toString() => message;
}

class CustomerLocation {
  const CustomerLocation({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.timestamp,
  });

  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime? timestamp;

  factory CustomerLocation.fromPosition(Position position) {
    return CustomerLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      timestamp: position.timestamp,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      if (accuracy != null) 'accuracy': accuracy,
      if (timestamp != null) 'timestamp': timestamp!.toIso8601String(),
    };
  }
}

class LocationService {
  const LocationService();

  /// Verifica se o serviço de localização está ativo.
  Future<bool> isLocationServiceEnabled() {
    return Geolocator.isLocationServiceEnabled();
  }

  /// Retorna a permissão atual sem abrir a solicitação ao cliente.
  Future<LocationPermission> checkPermission() {
    return Geolocator.checkPermission();
  }

  /// Solicita permissão de localização.
  Future<LocationPermission> requestPermission() {
    return Geolocator.requestPermission();
  }

  /// Obtém a localização atual do cliente.
  ///
  /// Este método:
  /// 1. verifica se o GPS/localização está disponível;
  /// 2. verifica a permissão;
  /// 3. solicita a permissão quando necessário;
  /// 4. retorna latitude e longitude;
  /// 5. converte erros técnicos em mensagens amigáveis.
  Future<CustomerLocation> getCurrentLocation({
    Duration timeout = const Duration(seconds: 20),
    LocationAccuracy accuracy = LocationAccuracy.high,
  }) async {
    try {
      final serviceEnabled = await isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw const LocationFailure(
          type: LocationFailureType.serviceDisabled,
          message:
              'A localização do dispositivo está desativada. Ative a localização para encontrar restaurantes próximos.',
        );
      }

      var permission = await checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw const LocationFailure(
          type: LocationFailureType.permissionDenied,
          message:
              'A permissão de localização foi negada. Você ainda poderá escolher sua cidade ou bairro manualmente.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        throw const LocationFailure(
          type: LocationFailureType.permissionDeniedForever,
          message:
              'A permissão de localização está bloqueada. Libere o acesso nas configurações do dispositivo.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          timeLimit: timeout,
        ),
      );

      return CustomerLocation.fromPosition(position);
    } on LocationFailure {
      rethrow;
    } on TimeoutException {
      throw const LocationFailure(
        type: LocationFailureType.timeout,
        message:
            'A localização demorou para responder. Verifique sua conexão e tente novamente.',
      );
    } on LocationServiceDisabledException {
      throw const LocationFailure(
        type: LocationFailureType.serviceDisabled,
        message:
            'A localização do dispositivo está desativada. Ative a localização para continuar.',
      );
    } on PermissionDeniedException {
      throw const LocationFailure(
        type: LocationFailureType.permissionDenied,
        message:
            'O aplicativo não recebeu permissão para acessar sua localização.',
      );
    } catch (_) {
      throw const LocationFailure(
        type: LocationFailureType.unknown,
        message:
            'Não foi possível obter sua localização neste momento. Tente novamente.',
      );
    }
  }

  /// Retorna a última localização conhecida, quando disponível.
  ///
  /// Não solicita permissão automaticamente.
  Future<CustomerLocation?> getLastKnownLocation() async {
    try {
      final permission = await checkPermission();

      final hasPermission =
          permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;

      if (!hasPermission) {
        return null;
      }

      final position = await Geolocator.getLastKnownPosition();

      if (position == null) {
        return null;
      }

      return CustomerLocation.fromPosition(position);
    } catch (_) {
      return null;
    }
  }

  /// Calcula a distância em metros entre dois pontos.
  double calculateDistanceInMeters({
    required double startLatitude,
    required double startLongitude,
    required double endLatitude,
    required double endLongitude,
  }) {
    return Geolocator.distanceBetween(
      startLatitude,
      startLongitude,
      endLatitude,
      endLongitude,
    );
  }

  /// Calcula a distância em quilômetros entre dois pontos.
  double calculateDistanceInKm({
    required double startLatitude,
    required double startLongitude,
    required double endLatitude,
    required double endLongitude,
  }) {
    final distanceInMeters = calculateDistanceInMeters(
      startLatitude: startLatitude,
      startLongitude: startLongitude,
      endLatitude: endLatitude,
      endLongitude: endLongitude,
    );

    return distanceInMeters / 1000;
  }

  /// Verifica se um restaurante está dentro do raio de entrega.
  bool isInsideDeliveryRadius({
    required double customerLatitude,
    required double customerLongitude,
    required double restaurantLatitude,
    required double restaurantLongitude,
    required double deliveryRadiusKm,
  }) {
    if (deliveryRadiusKm <= 0) {
      return false;
    }

    final distanceInKm = calculateDistanceInKm(
      startLatitude: customerLatitude,
      startLongitude: customerLongitude,
      endLatitude: restaurantLatitude,
      endLongitude: restaurantLongitude,
    );

    return distanceInKm <= deliveryRadiusKm;
  }

  /// Abre as configurações de localização do aparelho.
  Future<bool> openLocationSettings() {
    return Geolocator.openLocationSettings();
  }

  /// Abre as configurações do aplicativo para liberar a permissão.
  Future<bool> openAppSettings() {
    return Geolocator.openAppSettings();
  }
}
