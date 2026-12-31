import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<bool> saveBinaryFileImpl({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  if (bytes.isEmpty) return false;
  final savedPath = await FilePicker.platform.saveFile(
    fileName: fileName,
    bytes: bytes,
  );
  return savedPath != null && savedPath.isNotEmpty;
}
