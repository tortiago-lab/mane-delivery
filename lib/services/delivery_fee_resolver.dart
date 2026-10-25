/// Matches the profile's neighborhood to the restaurant's configured rates.
class DeliveryFeeResolver {
  DeliveryFeeResolver._();

  static String normalize(String value) {
    var result = value.trim().toLowerCase();
    const replacements = {
      'á': 'a',
      'à': 'a',
      'ã': 'a',
      'â': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'õ': 'o',
      'ô': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    replacements.forEach((from, to) => result = result.replaceAll(from, to));
    return result
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  /// A missing match is an unsupported address, never a zero-price delivery.
  static String? findNeighborhoodKey(
    Map<String, double> fees,
    String neighborhood,
  ) {
    final target = normalize(neighborhood);
    if (target.isEmpty) return null;
    for (final key in fees.keys) {
      if (normalize(key) == target) return key;
    }
    return null;
  }
}
