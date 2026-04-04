import 'package:supabase_flutter/supabase_flutter.dart';

class AppError implements Exception {
  final String userMessage;
  final String technicalMessage;
  final String? code;

  const AppError({
    required this.userMessage,
    required this.technicalMessage,
    this.code,
  });

  @override
  String toString() => technicalMessage;
}

class AppErrorMapper {
  static String toDisplayMessage(Object error) {
    if (error is AppError) return error.userMessage;

    if (error is AuthException) {
      return _mapText(error.message, fallback: 'Đăng nhập thất bại. Vui lòng thử lại.');
    }

    if (error is PostgrestException) {
      final raw = [error.code, error.message, error.details, error.hint]
          .whereType<String>()
          .where((e) => e.trim().isNotEmpty)
          .join(' | ');
      return _mapText(raw, fallback: 'Yêu cầu dữ liệu thất bại.');
    }

    if (error is StorageException) {
      return _mapText(error.message, fallback: 'Không thể tải tệp lên hoặc đọc tệp đính kèm.');
    }

    if (error is FunctionException) {
      return _mapText(error.details ?? error.reasonPhrase ?? error.toString(), fallback: 'Dịch vụ xử lý nền đang lỗi.');
    }

    return _mapText(error.toString(), fallback: 'Đã có lỗi xảy ra.');
  }

  static String _mapText(String raw, {required String fallback}) {
    final cleaned = raw.replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
    final lower = cleaned.toLowerCase();

    if (cleaned.isEmpty) return fallback;
    if (lower.contains('row-level security') || lower.contains('permission denied')) {
      return 'Bạn không có quyền thực hiện thao tác này.';
    }
    if (lower.contains('duplicate key')) {
      return 'Dữ liệu bị trùng. Vui lòng kiểm tra lại mã chứng từ hoặc bản ghi đã tồn tại.';
    }
    if (lower.contains('jwt') || lower.contains('auth') || lower.contains('token')) {
      return 'Phiên đăng nhập đã hết hạn hoặc không hợp lệ. Vui lòng đăng nhập lại.';
    }
    if (lower.contains('network') || lower.contains('socket') || lower.contains('timeout')) {
      return 'Kết nối mạng đang gặp sự cố. Vui lòng thử lại.';
    }
    if (lower.contains('forbidden_warehouse')) {
      return 'Bạn không được phép truy cập warehouse này.';
    }
    if (lower.contains('attachment_not_found')) {
      return 'Không tìm thấy tệp đính kèm.';
    }
    if (lower.contains('file_too_large')) {
      return 'Tệp quá lớn so với giới hạn cho phép.';
    }
    if (lower.contains('missing_supabase_url') || lower.contains('supabase_url')) {
      return 'Ứng dụng chưa được cấu hình môi trường đầy đủ.';
    }
    return cleaned;
  }
}
