import 'dart:typed_data';

import 'file_saver_stub.dart'
    if (dart.library.js_interop) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart';

/// Saves or triggers a direct browser download for binary bytes (such as PDF
/// exports) across Web, Android, iOS, and Desktop.
Future<bool> saveBinaryFile({
  required String fileName,
  required Uint8List bytes,
  String mimeType = 'application/pdf',
}) {
  return saveBinaryFileImpl(
    fileName: fileName,
    bytes: bytes,
    mimeType: mimeType,
  );
}
