import '../models/user_profile_model.dart';

abstract class AuthRepository {
  Future<UserProfileModel?> getCurrentUser();

  Future<UserProfileModel> signIn({required String email, required String displayName});

  Future<void> signOut();

  /// Token để gọi backend (JWT/bearer). Local backend có thể return null.
  Future<String?> getAccessToken();
}

