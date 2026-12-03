import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../firebase_store.dart';
import '../services/photo_picker.dart';

class PhotoInput extends StatefulWidget {
  const PhotoInput({
    super.key,
    required this.label,
    required this.onChanged,
    this.bytes,
    this.url,
    this.enabled = true,
    this.onPickingChanged,
  });
  final String label;
  final Uint8List? bytes;
  final String? url;
  final bool enabled;
  final ValueChanged<Uint8List?> onChanged;
  final ValueChanged<bool>? onPickingChanged;

  @override
  State<PhotoInput> createState() => _PhotoInputState();
}

class _PhotoInputState extends State<PhotoInput> {
  bool _picking = false;
  Future<void> _pick() async {
    setState(() => _picking = true);
    widget.onPickingChanged?.call(true);
    try {
      final bytes = await pickPhoto();
      if (mounted && bytes != null) widget.onChanged(bytes);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(firebaseMessage(error))));
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
        widget.onPickingChanged?.call(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = widget.bytes != null || widget.url != null;
    final enabled = widget.enabled && !_picking;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (hasPhoto)
          SizedBox(
            height: 160,
            child: StoredPhoto(
              bytes: widget.bytes,
              url: widget.url,
              fit: BoxFit.contain,
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: enabled ? _pick : null,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                _picking
                    ? 'Membuka foto...'
                    : hasPhoto
                    ? 'Ganti foto'
                    : 'Pilih foto',
              ),
            ),
            if (hasPhoto)
              TextButton(
                onPressed: enabled ? () => widget.onChanged(null) : null,
                child: const Text('Hapus foto'),
              ),
          ],
        ),
        const Text(
          'JPG, PNG, atau WebP • Maksimal 5 MB',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}

class StoredPhoto extends StatelessWidget {
  const StoredPhoto({
    super.key,
    this.url,
    this.bytes,
    this.fit = BoxFit.cover,
    this.fallback = const Icon(Icons.image_outlined),
  });
  final String? url;
  final Uint8List? bytes;
  final BoxFit fit;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    if (bytes != null) {
      return Image.memory(
        bytes!,
        fit: fit,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    if (url == null || url!.isEmpty) return fallback;
    return Image.network(
      url!,
      fit: fit,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const Center(child: CircularProgressIndicator()),
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
