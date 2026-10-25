/// Tabela inicial de taxas por bairro para todos os restaurantes.
const defaultNeighborhoodDeliveryFees = <String, double>{
  'Saco Grande': 5,
  'Monte Verde': 7,
  'João Paulo': 8,
  'Cacupé': 9,
  'Itacorubi': 10,
  'Santa Mônica': 12,
};

String _normalize(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[áàâãä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[íìîï]'), 'i')
    .replaceAll(RegExp(r'[óòôõö]'), 'o')
    .replaceAll(RegExp(r'[úùûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-');

Map<String, double> restaurantDeliveryFees(Map<String, dynamic>? settings) {
  if (settings == null) return <String, double>{};
  final fees = <String, double>{...defaultNeighborhoodDeliveryFees};
  final raw = settings?['deliveryFees'];
  if (raw is Map) {
    for (final entry in raw.entries) {
      final key = entry.key.toString().trim();
      final value = entry.value;
      final fee = value is num
          ? value.toDouble()
          : double.tryParse(value.toString().trim().replaceAll(',', '.'));
      if (key.isEmpty || fee == null || !fee.isFinite || fee < 0) continue;
      // Uma taxa cadastrada substitui o padrão, inclusive com chave sem acento.
      fees.removeWhere(
        (existing, _) => _normalize(existing) == _normalize(key),
      );
      fees[key] = fee;
    }
  }
  return fees;
}
