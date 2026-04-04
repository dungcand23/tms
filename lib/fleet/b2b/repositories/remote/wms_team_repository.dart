import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../fleet_config.dart';
import '../../../services/remote_repository_support.dart';
import '../../models/b2b_role.dart';
import '../../models/team_model.dart';
import '../../models/team_member_model.dart';
import '../auth_repository.dart';
import '../team_repository.dart';

class WmsTeamRepository implements TeamRepository {
  final String baseUrl;
  final AuthRepository _auth;
  final http.Client _client;

  WmsTeamRepository({
    required AuthRepository auth,
    String? baseUrl,
    http.Client? client,
  })  : _auth = auth,
        baseUrl = (baseUrl ?? FleetConfig.safeWmsBaseUrl),
        _client = client ?? http.Client();

  Future<Map<String, String>> _headers() async {
    final token = await _auth.getAccessToken();
    final h = <String, String>{'content-type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      h['authorization'] = 'Bearer $token';
    }
    return h;
  }

  void _ensureConfigured() {
    if (baseUrl.isEmpty) {
      throw const RemoteRepositoryException('WMS_BASE_URL is empty. Set WMS_BASE_URL or use B2B_BACKEND_MODE=local');
    }
  }

  @override
  Future<TeamModel> createTeam({
    required String name,
    required String createdByUserId,
    required String ownerUserId,
    required String ownerEmail,
    required String ownerDisplayName,
  }) async {
    _ensureConfigured();
    final uri = Uri.parse('$baseUrl/teams');
    final res = await RemoteRepositorySupport.guard(() async => _client.post(
      uri,
      headers: await _headers(),
      body: jsonEncode({
        'name': name,
        'createdBy': createdByUserId,
        'ownerUserId': ownerUserId,
        'ownerEmail': ownerEmail,
        'ownerDisplayName': ownerDisplayName,
      }),
    ), action: 'create team');

    return TeamModel.fromJson(RemoteRepositorySupport.decodeMap(res, action: 'create team'));
  }

  @override
  Future<TeamModel?> joinTeamByCode({
    required String joinCode,
    required String userId,
    required String email,
    required String displayName,
  }) async {
    _ensureConfigured();
    final uri = Uri.parse('$baseUrl/teams/join');
    final res = await RemoteRepositorySupport.guard(() async => _client.post(
      uri,
      headers: await _headers(),
      body: jsonEncode({
        'joinCode': joinCode,
        'userId': userId,
        'email': email,
        'displayName': displayName,
      }),
    ), action: 'join team');
    if (res.statusCode == 404) return null;
    return TeamModel.fromJson(RemoteRepositorySupport.decodeMap(res, action: 'join team'));
  }

  @override
  Future<TeamModel?> getTeamById(String teamId) async {
    _ensureConfigured();
    final uri = Uri.parse('$baseUrl/teams/$teamId');
    final res = await RemoteRepositorySupport.guard(() async => _client.get(uri, headers: await _headers()), action: 'get team');
    if (res.statusCode == 404) return null;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RemoteRepositoryException('Failed to get team', statusCode: res.statusCode);
    }
    return TeamModel.fromJson(RemoteRepositorySupport.decodeMap(res, action: 'get team'));
  }

  @override
  Future<List<TeamMemberModel>> listMembers(String teamId) async {
    _ensureConfigured();
    final uri = Uri.parse('$baseUrl/teams/$teamId/members');
    final res = await RemoteRepositorySupport.guard(() async => _client.get(uri, headers: await _headers()), action: 'list members');
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RemoteRepositoryException('Failed to list team members', statusCode: res.statusCode);
    }
    final decoded = jsonDecode(res.body);
    final list = decoded is List ? decoded : (decoded is Map ? (decoded['members'] as List? ?? const []) : const []);
    return list
        .map((e) => TeamMemberModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<B2BRole?> getUserRole({required String teamId, required String userId}) async {
    final members = await listMembers(teamId);
    for (final m in members) {
      if (m.userId == userId) return m.role;
    }
    return null;
  }

  @override
  Future<bool> updateMemberRole({required String teamId, required String userId, required B2BRole role}) async {
    _ensureConfigured();
    final uri = Uri.parse('$baseUrl/teams/$teamId/members/$userId');
    final res = await RemoteRepositorySupport.guard(() async => _client.patch(
      uri,
      headers: await _headers(),
      body: jsonEncode({'role': role.value}),
    ), action: 'update member role');
    if (res.statusCode == 404) return false;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RemoteRepositoryException('Failed to update member role', statusCode: res.statusCode);
    }
    return true;
  }
}

