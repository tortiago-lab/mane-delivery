class PixPayloadService {
  const PixPayloadService._();

  static String generate({
    required String pixKey,
    required double amount,
    required String merchantName,
    required String merchantCity,
    required String transactionId,
  }) {
    final normalizedKey = pixKey.trim();

    if (normalizedKey.isEmpty) {
      throw ArgumentError('A chave Pix não pode ficar vazia.');
    }

    if (normalizedKey.length > 77) {
      throw ArgumentError('A chave Pix informada é muito longa.');
    }

    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError('O valor do Pix precisa ser maior que zero.');
    }

    final normalizedName = _normalizeText(
      merchantName,
      maxLength: 25,
      fallback: 'RESTAURANTE',
    );

    final normalizedCity = _normalizeText(
      merchantCity,
      maxLength: 15,
      fallback: 'FLORIANOPOLIS',
    );

    final normalizedTransactionId = _normalizeTransactionId(transactionId);

    final merchantAccountInformation =
        _field('00', 'BR.GOV.BCB.PIX') + _field('01', normalizedKey);

    final additionalData = _field('05', normalizedTransactionId);

    final payloadWithoutCrc =
        _field('00', '01') +
        _field('26', merchantAccountInformation) +
        _field('52', '0000') +
        _field('53', '986') +
        _field('54', amount.toStringAsFixed(2)) +
        _field('58', 'BR') +
        _field('59', normalizedName) +
        _field('60', normalizedCity) +
        _field('62', additionalData);

    final payloadForCrc = '${payloadWithoutCrc}6304';
    final crc = _calculateCrc16(payloadForCrc);

    return '$payloadForCrc$crc';
  }

  static String _field(String id, String value) {
    final length = value.length.toString().padLeft(2, '0');

    return '$id$length$value';
  }

  static String _normalizeTransactionId(String value) {
    final normalized = _removeAccents(
      value,
    ).toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

    if (normalized.isEmpty) {
      return '***';
    }

    if (normalized.length > 25) {
      return normalized.substring(0, 25);
    }

    return normalized;
  }

  static String _normalizeText(
    String value, {
    required int maxLength,
    required String fallback,
  }) {
    var normalized = _removeAccents(value)
        .toUpperCase()
        .replaceAll(RegExp('[^A-Z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalized.isEmpty) {
      normalized = fallback;
    }

    if (normalized.length > maxLength) {
      normalized = normalized.substring(0, maxLength).trim();
    }

    return normalized;
  }

  static String _removeAccents(String value) {
    const replacements = <String, String>{
      'Á': 'A',
      'À': 'A',
      'Â': 'A',
      'Ã': 'A',
      'Ä': 'A',
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'É': 'E',
      'È': 'E',
      'Ê': 'E',
      'Ë': 'E',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'Í': 'I',
      'Ì': 'I',
      'Î': 'I',
      'Ï': 'I',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'Ó': 'O',
      'Ò': 'O',
      'Ô': 'O',
      'Õ': 'O',
      'Ö': 'O',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'Ú': 'U',
      'Ù': 'U',
      'Û': 'U',
      'Ü': 'U',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'Ç': 'C',
      'ç': 'c',
      'Ñ': 'N',
      'ñ': 'n',
    };

    final result = StringBuffer();

    for (final character in value.split('')) {
      result.write(replacements[character] ?? character);
    }

    return result.toString();
  }

  static String _calculateCrc16(String payload) {
    var crc = 0xFFFF;

    for (final byte in payload.codeUnits) {
      crc ^= byte << 8;

      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }

    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }
}
