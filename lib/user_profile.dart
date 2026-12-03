import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'services/cloudinary_service.dart';

enum ProfilePhotoKind {
  profile('profilePhotoUrl'),
  store('storeLogoUrl'),
  qris('qrisPhotoUrl');

  const ProfilePhotoKind(this.field);
  final String field;
}

Future<void> saveProfileWithPhoto(
  DocumentReference<Map<String, dynamic>> ref,
  Map<String, dynamic> values, {
  ProfilePhotoKind? kind,
  Uint8List? photo,
  bool removePhoto = false,
  CloudinaryService? uploader,
}) async {
  final changes = Map<String, dynamic>.of(values);
  if (kind != null) {
    if (photo != null) {
      changes[kind.field] = await (uploader ?? CloudinaryService()).uploadPhoto(
        photo,
      );
    } else if (removePhoto) {
      changes[kind.field] = null;
    }
  }
  await ref.set({
    ...changes,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));
}

/// Backfills identity for new and existing accounts without replacing store data.
Future<void> syncUserProfile(
  DocumentReference<Map<String, dynamic>> ref, {
  required String? email,
  required String? name,
}) => ref.firestore.runTransaction((transaction) async {
  final snapshot = await transaction.get(ref);
  final profile = snapshot.data() ?? {};
  final changes = <String, dynamic>{};
  if (email != null && profile['email'] != email) {
    changes['email'] = email;
  }
  if ((profile['name'] as String? ?? '').isEmpty &&
      name != null &&
      name.isNotEmpty) {
    changes['name'] = name;
  }
  if (changes.isNotEmpty) {
    final data = {...changes, 'updatedAt': FieldValue.serverTimestamp()};
    if (snapshot.exists) {
      transaction.update(ref, data);
    } else {
      transaction.set(ref, data);
    }
  }
});
