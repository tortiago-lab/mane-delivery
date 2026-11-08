import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/neighborhood_delivery_fees.dart';

void main() {
  test('aplica a tabela inicial a todos os restaurantes', () {
    for (final settings in <Map<String, dynamic>>[
      {'neighborhood': 'Saco Grande'},
      {'neighborhood': 'Centro'},
      {'deliveryFeeMode': 'fixed'},
      {},
    ]) {
      expect(restaurantDeliveryFees(settings), {
        'Saco Grande': 5.0,
        'Monte Verde': 7.0,
        'João Paulo': 8.0,
        'Cacupé': 9.0,
        'Itacorubi': 10.0,
        'Santa Mônica': 12.0,
      });
    }
  });

  test('não inventa restaurante quando os dados estão ausentes', () {
    expect(restaurantDeliveryFees(null), isEmpty);
  });

  test('cada restaurante tem suas próprias taxas', () {
    final first = restaurantDeliveryFees({
      'deliveryFees': {'Saco Grande': 6},
    });
    final second = restaurantDeliveryFees({
      'deliveryFees': {'Saco Grande': 9},
    });
    expect(first['Saco Grande'], 6);
    expect(second['Saco Grande'], 9);
    expect(restaurantDeliveryFees({})['Saco Grande'], 5);
  });

  test('preserva taxas cadastradas sem duplicar bairros normalizados', () {
    final fees = restaurantDeliveryFees({
      'bairro': 'saco-grande',
      'deliveryFees': {'joao-paulo': '8,50', 'Cacupé': 0, 'Centro': 15},
    });
    expect(fees.length, 7);
    expect(fees.containsKey('João Paulo'), isFalse);
    expect(fees['joao-paulo'], 8.5);
    expect(fees['Cacupé'], 0);
    expect(fees['Centro'], 15);
  });

  test('ignora taxas inválidas sem apagar o padrão', () {
    final fees = restaurantDeliveryFees({
      'neighborhoodName': 'Saco Grande',
      'deliveryFees': {'Cacupé': -1, 'Itacorubi': 'NaN', '': 2},
    });
    expect(fees, defaultNeighborhoodDeliveryFees);
  });
}
