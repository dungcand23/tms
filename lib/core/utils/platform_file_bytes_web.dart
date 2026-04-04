import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<Uint8List> readPlatformFileBytesImpl(PlatformFile file) async {
  final bytes = file.bytes;
  if (bytes == null) {
    throw StateError('Trên Web cần bật withData=true để lấy bytes.');
  }
  return bytes;
}
