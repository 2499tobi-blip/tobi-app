import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(
    JSArray<JSUint8Array> parts,
    JSObject? options,
  );
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_JsBlob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

@JS('document')
external _JsDocument get _document;

extension type _JsDocument._(JSObject _) implements JSObject {
  external _JsAnchor createElement(String tag);
  external _JsNode? get body;
}

extension type _JsNode._(JSObject _) implements JSObject {
  external void appendChild(_JsAnchor child);
  external void removeChild(_JsAnchor child);
}

extension type _JsAnchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

Future<bool> saveBinaryFileImpl({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  if (bytes.isEmpty) return false;
  final options = JSObject();
  options.setProperty('type'.toJS, mimeType.toJS);
  final blob = _JsBlob(<JSUint8Array>[bytes.toJS].toJS, options);
  final url = _createObjectUrl(blob);
  final anchor = _document.createElement('a');
  anchor.href = url;
  anchor.download = fileName;
  final body = _document.body;
  body?.appendChild(anchor);
  anchor.click();
  body?.removeChild(anchor);
  Future<void>.delayed(
    const Duration(seconds: 2),
    () => _revokeObjectUrl(url),
  );
  return true;
}
