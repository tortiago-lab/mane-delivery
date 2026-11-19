import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/product_image_url.dart';

void main() {
  const original =
      'https://res.cloudinary.com/demo/image/upload/v123/folder/pizza.jpg';

  test('requests efficient versioned Cloudinary image without cropping', () {
    expect(
      productImageUrl(original, maximumWidth: 600),
      'https://res.cloudinary.com/demo/image/upload/f_auto,q_auto:good,c_limit,w_600/v123/folder/pizza.jpg',
    );
  });
  test('does not stack transformations on repeated calls', () {
    final small = productImageUrl(original, maximumWidth: 600);
    expect(productImageUrl(small), productImageUrl(original));
  });
  test('caps delivery dimensions at 1600 and preserves unsupported sources', () {
    expect(
      productImageUrl(original, maximumWidth: 2000),
      'https://res.cloudinary.com/demo/image/upload/f_auto,q_auto:good,c_limit,w_1600/v123/folder/pizza.jpg',
    );
    expect(
      productImageUrl(original),
      'https://res.cloudinary.com/demo/image/upload/f_auto,q_auto:good,c_limit,w_1000/v123/folder/pizza.jpg',
    );
    for (final value in [
      'https://example.com/image/upload/v123/photo.jpg',
      'https://res.cloudinary.com/demo/image/upload/s--signed--/v123/photo.jpg',
      'https://res.cloudinary.com/demo/image/upload/c_crop,w_200/v123/photo.jpg',
      '$original?token=secret',
    ]) {
      expect(productImageUrl(value), value);
    }
  });
}
