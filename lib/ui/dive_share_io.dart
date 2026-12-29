import 'package:flutter/services.dart';

const _share = MethodChannel('fishing/share');

Future<bool> sharePngBytes(Uint8List bytes, String text) async {
  try {
    return await _share.invokeMethod<bool>('image', {'bytes': bytes, 'text': text}) ?? false;
  } catch (_) {
    return false;
  }
}
