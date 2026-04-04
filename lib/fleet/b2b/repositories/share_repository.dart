import '../models/route_share_payload.dart';

abstract class ShareRepository {
  /// Tạo share code từ payload.
  Future<String> createShareCode(RouteSharePayload payload);

  /// Resolve share code -> payload.
  Future<RouteSharePayload?> resolveShareCode(String code);

  /// Trích code từ input: code thô hoặc link có `?code=...`.
  String? extractCode(String input);
}

