import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'platform_file_bytes_web.dart'
  if (dart.library.io) 'platform_file_bytes_io.dart';

/// Reads bytes from [PlatformFile] in a cross-platform way.
///
/// - On Web: relies on [PlatformFile.bytes]
/// - On IO platforms: uses bytes if present, otherwise reads from [PlatformFile.path]
Future<Uint8List> readPlatformFileBytes(PlatformFile file) => readPlatformFileBytesImpl(file);
