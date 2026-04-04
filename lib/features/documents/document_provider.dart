import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/document.dart';
import '../../core/providers.dart';

final documentProvider = FutureProvider.family<Document, String>((ref, docId) async {
  final api = ref.watch(wmsApiProvider);
  final row = await api.getDocument(docId);
  final payload = (row['payload'] as Map).cast<String, dynamic>();
  return Document.fromJson(payload);
});
