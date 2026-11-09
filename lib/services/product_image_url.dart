/// Delivery-only optimization: no cropping/upscaling or changes to stored URLs.
String productImageUrl(String original, {int maximumWidth = 1000}) {
  final clean = original.trim();
  final uri = Uri.tryParse(clean);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'res.cloudinary.com' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      maximumWidth <= 0) {
    return clean;
  }
  const marker = '/image/upload/';
  final index = uri.path.indexOf(marker);
  if (index < 0) return clean;
  var tail = uri.path.substring(index + marker.length);
  // Replace only our own transformation. Leave signed/custom transformations
  // untouched so existing crop coordinates and access signatures remain valid.
  tail = tail.replaceFirst(
    RegExp(r'^f_auto,q_auto:good,c_limit,w_[0-9]+/'),
    '',
  );
  if (!RegExp(r'^v[0-9]+/').hasMatch(tail)) return clean;
  final width = maximumWidth.clamp(1, 1600);
  return uri
      .replace(
        path:
            '${uri.path.substring(0, index + marker.length)}'
            'f_auto,q_auto:good,c_limit,w_$width/$tail',
      )
      .toString();
}

/// Bound image memory to its display size. Bucket sizes to reuse cached images
/// across small layout changes; 2x keeps mobile photos sharp without 3x/4x cost.
int imageDecodeWidth(
  double logicalWidth,
  double devicePixelRatio, {
  int maximumWidth = 1600,
}) {
  assert(maximumWidth > 0);
  final width = logicalWidth.isFinite && logicalWidth > 0
      ? logicalWidth
      : 400.0;
  final ratio = devicePixelRatio.isFinite && devicePixelRatio > 0
      ? devicePixelRatio.clamp(1.0, 2.0)
      : 1.0;
  return ((width * ratio / 64).ceil() * 64).clamp(1, maximumWidth);
}
