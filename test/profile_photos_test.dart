import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nalara/services/cloudinary_service.dart';
import 'package:nalara/user_profile.dart';
import 'package:nalara/widgets/photo_input.dart';
import 'package:nalara/screens/profile_screen.dart';
import 'package:nalara/session.dart';
import 'package:nalara/products.dart';
import 'package:nalara/screens/cashier_screen.dart';

void main() {
  testWidgets(
    'Cashier shows the full QRIS image and still requires confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      StoreSession.instance.profile = {
        'qrisPhotoUrl':
            'https://res.cloudinary.com/dosrtdg22/image/upload/v1/qris.png',
      };
      ProductCatalog.instance.replace([
        Product(
          id: 'p',
          name: 'Kopi',
          price: 100,
          cost: 0,
          stock: 1,
          minimumStock: 0,
        ),
      ]);
      addTearDown(() {
        StoreSession.instance.profile = {};
        ProductCatalog.instance.replace([]);
      });
      await tester.pumpWidget(const MaterialApp(home: CashierScreen()));
      await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Lanjutkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Lanjut Pembayaran'));
      await tester.pumpAndSettle();
      final method = find.byKey(const ValueKey('payment-method-QRIS'));
      await tester.ensureVisible(method);
      await tester.tap(method);
      await tester.pumpAndSettle();
      final image = find.descendant(
        of: find.byKey(const ValueKey('cashier-qris-image')),
        matching: find.byType(StoredPhoto),
      );
      expect(tester.widget<StoredPhoto>(image).fit, BoxFit.contain);
      final pay = find.byKey(const ValueKey('pay-qris'));
      expect(tester.widget<FilledButton>(pay).onPressed, isNull);
      final confirm = find.byKey(const ValueKey('qris-confirmed'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(pay).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
  );
  const url = 'https://res.cloudinary.com/dosrtdg22/image/upload/v1/photo.png';

  for (final kind in ProfilePhotoKind.values) {
    test(
      '${kind.name} upload, unchanged edit and removal preserve other fields',
      () async {
        var uploads = 0;
        final client = MockClient((_) async {
          uploads++;
          return http.Response(jsonEncode({'secure_url': url}), 200);
        });
        addTearDown(client.close);
        final uploader = CloudinaryService(client: client);
        final ref = FakeFirebaseFirestore().collection('users').doc('owner');
        await ref.set({'name': 'Pemilik', 'storeName': 'Toko'});
        await saveProfileWithPhoto(
          ref,
          {},
          kind: kind,
          photo: png,
          uploader: uploader,
        );
        expect((await ref.get()).data()![kind.field], url);
        await saveProfileWithPhoto(
          ref,
          {'name': 'Nama baru'},
          kind: kind,
          uploader: uploader,
        );
        expect((await ref.get()).data()![kind.field], url);
        expect(uploads, 1);
        await saveProfileWithPhoto(
          ref,
          {},
          kind: kind,
          removePhoto: true,
          uploader: uploader,
        );
        final data = (await ref.get()).data()!;
        expect(data[kind.field], isNull);
        expect(data['name'], 'Nama baru');
        expect(data['storeName'], 'Toko');
        expect(uploads, 1);
      },
    );
  }

  test('A failed photo upload does not save partial profile changes', () async {
    final ref = FakeFirebaseFirestore().collection('users').doc('owner');
    await ref.set({'name': 'Lama', 'qrisPhotoUrl': url});
    final client = MockClient(
      (_) async => http.Response('{"error":{"message":"Rejected"}}', 400),
    );
    addTearDown(client.close);
    await expectLater(
      saveProfileWithPhoto(
        ref,
        {'name': 'Baru'},
        kind: ProfilePhotoKind.qris,
        photo: png,
        uploader: CloudinaryService(client: client),
      ),
      throwsStateError,
    );
    expect((await ref.get()).data(), {'name': 'Lama', 'qrisPhotoUrl': url});
  });

  testWidgets('Photo removal is a draft and disabled while saving', (
    tester,
  ) async {
    var changed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhotoInput(
            label: 'Foto profil',
            bytes: png,
            enabled: false,
            onChanged: (_) => changed = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Hapus foto'));
    expect(changed, isFalse);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhotoInput(
            label: 'Foto profil',
            bytes: png,
            onChanged: (bytes) {
              changed = true;
              expect(bytes, isNull);
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Hapus foto'));
    expect(changed, isTrue);
  });

  testWidgets(
    'Profile and store forms expose photo controls without saving on cancel',
    (tester) async {
      StoreSession.instance.profile = {'name': 'Pemilik', 'storeName': 'Toko'};
      addTearDown(() => StoreSession.instance.profile = {});
      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.tap(find.byTooltip('Edit Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Foto profil'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Informasi Toko'));
      await tester.tap(find.text('Informasi Toko'));
      await tester.pumpAndSettle();
      expect(find.text('Logo toko'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(StoreSession.instance.profile, {
        'name': 'Pemilik',
        'storeName': 'Toko',
      });
    },
  );
}
