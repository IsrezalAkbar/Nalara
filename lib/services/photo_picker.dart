import 'dart:typed_data';
import 'dart:ui' show ImmutableBuffer, ImageDescriptor;

import 'package:file_selector/file_selector.dart';

/// Semua form memakai batas ukuran dan format yang sama.
Future<Uint8List?> pickPhoto() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Foto',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        uniformTypeIdentifiers: [
          'public.jpeg',
          'public.png',
          'org.webmproject.webp',
        ],
      ),
    ],
  );
  if (file == null) return null;
  if (await file.length() > 5 * 1024 * 1024) {
    throw StateError('Ukuran foto maksimal 5 MB.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
    throw StateError('Pilih foto berukuran 1 byte sampai 5 MB.');
  }
  final buffer = await ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ImageDescriptor.encoded(buffer);
    descriptor.dispose();
  } catch (_) {
    throw StateError('Foto tidak dapat dibuka. Pilih gambar lain.');
  } finally {
    buffer.dispose();
  }
  return bytes;
}
