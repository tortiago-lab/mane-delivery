class Restaurant {
  final String id;
  final String name;
  final String category;
  final double rating;
  final String deliveryTime;
  final double deliveryFee;
  final String image;
  final String description;
  final String address;
  final bool isOpen;
  final bool active;

  // Dados de localização.
  // Todos são opcionais para não quebrar restaurantes já cadastrados.
  final String cityId;
  final String cityName;
  final String stateCode;
  final String neighborhood;
  final double? latitude;
  final double? longitude;
  final double? deliveryRadiusKm;
  final bool locationEnabled;

  const Restaurant({
    this.id = '',
    required this.name,
    required this.category,
    required this.rating,
    required this.deliveryTime,
    required this.deliveryFee,
    required this.image,
    this.description = '',
    this.address = '',
    this.isOpen = true,
    this.active = true,
    this.cityId = '',
    this.cityName = '',
    this.stateCode = '',
    this.neighborhood = '',
    this.latitude,
    this.longitude,
    this.deliveryRadiusKm,
    this.locationEnabled = false,
  });

  factory Restaurant.fromMap({
    required String documentId,
    required Map<String, dynamic> data,
  }) {
    final restaurantId = _readString(
      data['restaurantId'],
      fallback: documentId,
    );

    final restaurantName = _readString(
      data['name'],
      fallback: _readString(data['restaurantName'], fallback: 'Restaurante'),
    );

    final restaurantCategory = _readCategory(data);

    final deliveryTimeValue =
        data['deliveryTime'] ?? data['deliveryTimeMinutes'];

    final locationData = _readLocationMap(data['location']);

    final latitude = _readLatitude(
      data['latitude'] ??
          data['lat'] ??
          locationData['latitude'] ??
          locationData['lat'],
    );

    final longitude = _readLongitude(
      data['longitude'] ??
          data['lng'] ??
          data['lon'] ??
          locationData['longitude'] ??
          locationData['lng'] ??
          locationData['lon'],
    );

    final hasValidLocation = latitude != null && longitude != null;

    return Restaurant(
      id: restaurantId,
      name: restaurantName,
      category: restaurantCategory,
      rating: _readRating(data['rating']),
      deliveryTime: _readDeliveryTime(deliveryTimeValue),
      deliveryFee: _readDouble(data['deliveryFee']),
      image: _readString(
        data['image'],
        fallback: _readString(data['imageUrl']),
      ),
      description: _readString(data['description']),
      address: _readString(data['address']),
      isOpen: _readBool(data['isOpen'], fallback: true),
      active: _readBool(data['active'], fallback: true),
      cityId: _readString(data['cityId']),
      cityName: _readString(
        data['cityName'],
        fallback: _readString(data['city']),
      ),
      stateCode: _readString(
        data['stateCode'],
        fallback: _readString(data['state']),
      ).toUpperCase(),
      neighborhood: _readString(
        data['neighborhood'],
        fallback: _readString(data['neighborhoodName']),
      ),
      latitude: latitude,
      longitude: longitude,
      deliveryRadiusKm: _readNullableDouble(
        data['deliveryRadiusKm'] ?? data['deliveryRadius'],
      ),
      locationEnabled: _readBool(
        data['locationEnabled'],
        fallback: hasValidLocation,
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'restaurantId': id,
      'name': name,
      'category': category,
      'rating': rating,
      'deliveryTime': deliveryTime,
      'deliveryFee': deliveryFee,
      'image': image,
      'description': description,
      'address': address,
      'isOpen': isOpen,
      'active': active,

      // Os campos opcionais só serão enviados quando tiverem valor.
      if (cityId.trim().isNotEmpty) 'cityId': cityId.trim(),
      if (cityName.trim().isNotEmpty) 'cityName': cityName.trim(),
      if (stateCode.trim().isNotEmpty)
        'stateCode': stateCode.trim().toUpperCase(),
      if (neighborhood.trim().isNotEmpty) 'neighborhood': neighborhood.trim(),
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (deliveryRadiusKm != null) 'deliveryRadiusKm': deliveryRadiusKm,
      'locationEnabled': locationEnabled,
    };
  }

  Restaurant copyWith({
    String? id,
    String? name,
    String? category,
    double? rating,
    String? deliveryTime,
    double? deliveryFee,
    String? image,
    String? description,
    String? address,
    bool? isOpen,
    bool? active,
    String? cityId,
    String? cityName,
    String? stateCode,
    String? neighborhood,
    double? latitude,
    double? longitude,
    double? deliveryRadiusKm,
    bool? locationEnabled,
  }) {
    return Restaurant(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      rating: rating ?? this.rating,
      deliveryTime: deliveryTime ?? this.deliveryTime,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      image: image ?? this.image,
      description: description ?? this.description,
      address: address ?? this.address,
      isOpen: isOpen ?? this.isOpen,
      active: active ?? this.active,
      cityId: cityId ?? this.cityId,
      cityName: cityName ?? this.cityName,
      stateCode: stateCode ?? this.stateCode,
      neighborhood: neighborhood ?? this.neighborhood,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      deliveryRadiusKm: deliveryRadiusKm ?? this.deliveryRadiusKm,
      locationEnabled: locationEnabled ?? this.locationEnabled,
    );
  }

  bool get hasLocation {
    return locationEnabled && latitude != null && longitude != null;
  }

  static String _readString(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';

    return text.isEmpty ? fallback : text;
  }

  static double _readDouble(dynamic value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }

    final normalizedValue = value
        ?.toString()
        .trim()
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .replaceAll(',', '.');

    return double.tryParse(normalizedValue ?? '') ?? fallback;
  }

  static double? _readNullableDouble(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is num) {
      return value.toDouble();
    }

    final normalizedValue = value
        .toString()
        .trim()
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .replaceAll(',', '.');

    if (normalizedValue.isEmpty) {
      return null;
    }

    return double.tryParse(normalizedValue);
  }

  static double? _readLatitude(dynamic value) {
    final latitude = _readNullableDouble(value);

    if (latitude == null) {
      return null;
    }

    if (latitude < -90 || latitude > 90) {
      return null;
    }

    return latitude;
  }

  static double? _readLongitude(dynamic value) {
    final longitude = _readNullableDouble(value);

    if (longitude == null) {
      return null;
    }

    if (longitude < -180 || longitude > 180) {
      return null;
    }

    return longitude;
  }

  static Map<String, dynamic> _readLocationMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  static double _readRating(dynamic value) {
    final parsedRating = _readDouble(value, fallback: 4.8);

    if (parsedRating <= 0) {
      return 4.8;
    }

    return parsedRating.clamp(0.0, 5.0).toDouble();
  }

  static bool _readBool(dynamic value, {required bool fallback}) {
    if (value is bool) {
      return value;
    }

    if (value is num) {
      return value != 0;
    }

    if (value is String) {
      final normalizedValue = value.trim().toLowerCase();

      if (normalizedValue == 'true' ||
          normalizedValue == '1' ||
          normalizedValue == 'yes' ||
          normalizedValue == 'sim') {
        return true;
      }

      if (normalizedValue == 'false' ||
          normalizedValue == '0' ||
          normalizedValue == 'no' ||
          normalizedValue == 'não' ||
          normalizedValue == 'nao') {
        return false;
      }
    }

    return fallback;
  }

  static String _readCategory(Map<String, dynamic> data) {
    final category = _readString(data['category']);

    if (category.isNotEmpty) {
      return category;
    }

    final categories = data['categories'];

    if (categories is List) {
      final validCategories = categories
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();

      if (validCategories.isNotEmpty) {
        return validCategories.join(' • ');
      }
    }

    return 'Restaurante';
  }

  static String _readDeliveryTime(dynamic value) {
    if (value is num) {
      return '${value.toInt()} min';
    }

    final deliveryTime = _readString(value);

    return deliveryTime.isEmpty ? '30–45 min' : deliveryTime;
  }
}
