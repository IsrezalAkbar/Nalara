import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Upload langsung menggunakan preset unsigned, tanpa API Secret di aplikasi.
class CloudinaryService {
  CloudinaryService({
    this.cloudName = const String.fromEnvironment(
      'CLOUDINARY_CLOUD_NAME',
      defaultValue: 'dosrtdg22',
    ),
    this.uploadPreset = const String.fromEnvironment(
      'CLOUDINARY_UPLOAD_PRESET',
      defaultValue: 'nalara_products',
    ),
    this.timeout = const Duration(seconds: 60),
    this._client,
  });

  final String cloudName;
  final String uploadPreset;
  final Duration timeout;
  final http.Client? _client;

  Future<String> uploadProductPhoto(Uint8List bytes) => uploadPhoto(bytes);

  Future<String> uploadPhoto(Uint8List bytes) async {
    if (cloudName.trim().isEmpty || uploadPreset.trim().isEmpty) {
      throw StateError('Konfigurasi Cloudinary belum diisi.');
    }
    if (bytes.isEmpty) throw StateError('File foto kosong.');
    if (bytes.length > 5 * 1024 * 1024) {
      throw StateError('Ukuran foto maksimal 5 MB.');
    }

    final String extension;
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      extension = 'jpg';
    } else if (bytes.length >= 8 &&
        _matches(bytes, 0, [137, 80, 78, 71, 13, 10, 26, 10])) {
      extension = 'png';
    } else if (bytes.length >= 12 &&
        _matches(bytes, 0, [82, 73, 70, 70]) &&
        _matches(bytes, 8, [87, 69, 66, 80])) {
      extension = 'webp';
    } else {
      throw StateError('Pilih foto JPG, PNG, atau WebP.');
    }

    final request =
        http.MultipartRequest(
            'POST',
            Uri.https('api.cloudinary.com', '/v1_1/$cloudName/image/upload'),
          )
          ..fields['upload_preset'] = uploadPreset
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              bytes,
              filename: 'product.$extension',
            ),
          );

    final client = _client ?? http.Client();
    try {
      // Batas waktu mencakup pengiriman file dan pembacaan respons.
      final response = await (() async {
        final stream = await client.send(request);
        return http.Response.fromStream(stream);
      })().timeout(timeout);

      final Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw StateError(
          'Respons upload tidak valid (${response.statusCode}). Coba lagi.',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw StateError('Respons upload foto tidak valid.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded['error'];
        final message = error is Map ? error['message'] : null;
        throw StateError(
          'Upload foto gagal: ${message ?? 'HTTP ${response.statusCode}'}',
        );
      }

      final url = decoded['secure_url'];
      final uri = url is String ? Uri.tryParse(url) : null;
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        throw StateError('Cloudinary tidak mengembalikan URL foto yang valid.');
      }
      return url as String;
    } on http.ClientException {
      throw StateError('Upload foto gagal. Periksa koneksi internet.');
    } finally {
      if (_client == null) client.close();
    }
  }

  static bool _matches(Uint8List bytes, int offset, List<int> signature) {
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }
}
