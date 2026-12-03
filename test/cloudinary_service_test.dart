import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nalara/products.dart';
import 'package:nalara/services/cloudinary_service.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
);
const _photoUrl =
    'https://res.cloudinary.com/dosrtdg22/image/upload/test-product.png';

void main() {
  test(
    'Uploads a multipart image with the unsigned preset and no secrets',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(
          request.url.toString(),
          'https://api.cloudinary.com/v1_1/dosrtdg22/image/upload',
        );
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data;'),
        );
        final body = latin1.decode(request.bodyBytes);
        expect(body, contains('name="upload_preset"'));
        expect(body, contains('nalara_products'));
        expect(body, contains('name="file"; filename="product.png"'));
        expect(request.headers.containsKey('authorization'), isFalse);
        expect(body, isNot(contains('api_secret')));
        return http.Response(jsonEncode({'secure_url': _photoUrl}), 200);
      });
      addTearDown(client.close);
      expect(
        await CloudinaryService(client: client).uploadProductPhoto(_png),
        _photoUrl,
      );
    },
  );

  test(
    'Rejects empty, oversized and unsupported files before sending',
    () async {
      final client = MockClient((_) async {
        fail('Invalid files must not be uploaded');
      });
      addTearDown(client.close);
      final service = CloudinaryService(client: client);
      for (final bytes in [
        Uint8List(0),
        Uint8List(5 * 1024 * 1024 + 1),
        Uint8List.fromList('not an image'.codeUnits),
      ]) {
        await expectLater(service.uploadProductPhoto(bytes), throwsStateError);
      }
    },
  );

  test('Cloudinary errors remain readable by the product form', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'message': 'Upload preset not found'},
        }),
        400,
      ),
    );
    addTearDown(client.close);
    await expectLater(
      CloudinaryService(client: client).uploadProductPhoto(_png),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Upload preset not found'),
        ),
      ),
    );
  });

  test(
    'Rejects malformed responses and missing or insecure image URLs',
    () async {
      for (final body in [
        '<html>Bad Gateway</html>',
        '[]',
        '{}',
        '{"secure_url":"http://example.com/image.png"}',
      ]) {
        final client = MockClient((_) async => http.Response(body, 200));
        addTearDown(client.close);
        await expectLater(
          CloudinaryService(client: client).uploadProductPhoto(_png),
          throwsStateError,
        );
      }
    },
  );

  test('Network failures produce an actionable error', () async {
    final client = MockClient(
      (_) async => throw http.ClientException('offline'),
    );
    addTearDown(client.close);
    await expectLater(
      CloudinaryService(client: client).uploadProductPhoto(_png),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('koneksi internet'),
        ),
      ),
    );
  });

  test('Upload has a timeout', () async {
    final pending = Completer<http.Response>();
    final client = MockClient((_) => pending.future);
    addTearDown(client.close);
    await expectLater(
      CloudinaryService(
        client: client,
        timeout: const Duration(milliseconds: 10),
      ).uploadProductPhoto(_png),
      throwsA(isA<TimeoutException>()),
    );
    pending.complete(http.Response('{}', 200));
  });

  test(
    'Uploaded URL survives Firestore reload and edits without a new photo',
    () async {
      var uploads = 0;
      final client = MockClient((_) async {
        uploads++;
        return http.Response(jsonEncode({'secure_url': _photoUrl}), 200);
      });
      addTearDown(client.close);
      final account = FakeFirebaseFirestore().collection('users').doc('owner');
      final catalog = ProductCatalog(
        account: account,
        photos: CloudinaryService(client: client),
      );
      await catalog.save(
        Product(
          id: 'photo-product',
          name: 'Kopi',
          price: 10000,
          cost: 4000,
          stock: 3,
          minimumStock: 1,
          photo: _png,
        ),
      );
      final ref = account.collection('products').doc('photo-product');
      final reloaded = Product.fromDocument(await ref.get());
      expect(reloaded.photoUrl, _photoUrl);
      expect(reloaded.photo, isNull);
      await catalog.save(reloaded.withStock(5), previous: reloaded);
      expect((await ref.get()).data()!['photoUrl'], _photoUrl);
      expect(uploads, 1);
    },
  );

  test('Failed upload leaves the existing product unchanged', () async {
    final account = FakeFirebaseFirestore().collection('users').doc('owner');
    await account.collection('products').doc('p').set({'name': 'Foto lama'});
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'message': 'Upload rejected'},
        }),
        400,
      ),
    );
    addTearDown(client.close);
    final catalog = ProductCatalog(
      account: account,
      photos: CloudinaryService(client: client),
    );
    await expectLater(
      catalog.save(
        Product(
          id: 'p',
          name: 'Foto baru',
          price: 10000,
          cost: 4000,
          stock: 3,
          minimumStock: 1,
          photo: _png,
        ),
      ),
      throwsStateError,
    );
    expect((await account.collection('products').doc('p').get()).data(), {
      'name': 'Foto lama',
    });
  });
}
