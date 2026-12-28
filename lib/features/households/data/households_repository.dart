import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/ui/dates.dart';
import '../../auth/session_controller.dart';

class Household {
  const Household({
    required this.id,
    required this.name,
    required this.splitPolicy,
    required this.plan,
    required this.currency,
    required this.myRole,
    required this.memberCount,
  });

  factory Household.fromJson(Json json) => Household(
    id: json['id'] as String,
    name: json['name'] as String,
    splitPolicy: json['splitPolicy'] as String,
    plan: json['plan'] as String,
    currency: json['currency'] as String,
    myRole: json['myRole'] as String,
    memberCount: json['memberCount'] as int,
  );

  final String id;
  final String name;

  /// `EQUAL` o `PROPORTIONAL`.
  final String splitPolicy;

  /// `FREE` o `PREMIUM`.
  final String plan;
  final String currency;

  /// `OWNER` o `MEMBER`.
  final String myRole;
  final int memberCount;

  bool get isOwner => myRole == 'OWNER';
}

class Member {
  const Member({required this.userId, required this.displayName, required this.email, required this.role});

  factory Member.fromJson(Json json) => Member(
    userId: json['userId'] as String,
    displayName: json['displayName'] as String,
    email: json['email'] as String,
    role: json['role'] as String,
  );

  final String userId;
  final String displayName;
  final String email;
  final String role;

  bool get isOwner => role == 'OWNER';
}

class Invitation {
  const Invitation({
    required this.id,
    required this.code,
    required this.expiresAt,
    this.uses = 0,
    this.maxUses,
    this.revoked = false,
  });

  factory Invitation.fromJson(Json json) => Invitation(
    id: json['id'] as String,
    code: json['code'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String).toLocal(),
    uses: json['uses'] as int? ?? 0,
    maxUses: json['maxUses'] as int?,
    revoked: json['revoked'] as bool? ?? false,
  );

  final String id;
  final String code;
  final DateTime expiresAt;
  final int uses;

  /// `null` = sin límite de usos.
  final int? maxUses;
  final bool revoked;

  /// Si todavía sirve para unirse.
  bool isUsable(DateTime now) => !revoked && now.isBefore(expiresAt) && (maxUses == null || uses < maxUses!);
}

/// Plan del hogar con sus límites (`null` = sin límite) y el uso actual.
class PlanInfo {
  const PlanInfo({
    required this.plan,
    required this.maxMembers,
    required this.maxStorageBytes,
    required this.historyMonths,
    required this.members,
    required this.storageBytes,
    required this.historyStart,
  });

  factory PlanInfo.fromJson(Json json) {
    final limits = json['limits'] as Json;
    final usage = json['usage'] as Json;
    return PlanInfo(
      plan: json['plan'] as String,
      maxMembers: limits['maxMembers'] as int?,
      maxStorageBytes: limits['maxStorageBytes'] as int?,
      historyMonths: limits['historyMonths'] as int?,
      members: usage['members'] as int,
      storageBytes: usage['storageBytes'] as int,
      historyStart: Dates.fromApiOrNull(usage['historyStart']),
    );
  }

  final String plan;
  final int? maxMembers;
  final int? maxStorageBytes;
  final int? historyMonths;
  final int members;
  final int storageBytes;
  final DateTime? historyStart;

  bool get isPremium => plan == 'PREMIUM';
}

class HouseholdsRepository {
  HouseholdsRepository(this._api);

  final ApiClient _api;

  Future<List<Household>> mine() async =>
      (await _api.get('/api/households') as List).map((h) => Household.fromJson(h as Json)).toList();

  Future<Household> get(String id) async => Household.fromJson(await _api.get('/api/households/$id') as Json);

  Future<Household> create(String name, {String splitPolicy = 'EQUAL'}) async => Household.fromJson(
    await _api.post('/api/households', body: {'name': name.trim(), 'splitPolicy': splitPolicy}) as Json,
  );

  Future<Household> join(String code) async =>
      Household.fromJson(await _api.post('/api/invitations/${Uri.encodeComponent(code.trim())}/accept') as Json);

  Future<List<Member>> members(String householdId) async =>
      (await _api.get('/api/households/$householdId/members') as List).map((m) => Member.fromJson(m as Json)).toList();

  Future<Invitation> invite(String householdId) async =>
      Invitation.fromJson(await _api.post('/api/households/$householdId/invitations', body: const {}) as Json);

  /// Las que aún sirven para unirse (solo OWNER).
  Future<List<Invitation>> usableInvitations(String householdId) async {
    final json = await _api.get('/api/households/$householdId/invitations') as List;
    final now = DateTime.now();
    return json.map((i) => Invitation.fromJson(i as Json)).where((i) => i.isUsable(now)).toList();
  }

  Future<void> revokeInvitation(String householdId, String invitationId) =>
      _api.delete('/api/households/$householdId/invitations/$invitationId');

  /// Da o quita el papel de propietario (solo OWNER). La API no deja el hogar sin ninguno.
  Future<void> changeRole(String householdId, String userId, {required bool owner}) =>
      _api.patch('/api/households/$householdId/members/$userId', body: {'role': owner ? 'OWNER' : 'MEMBER'});

  Future<void> removeMember(String householdId, String userId) =>
      _api.delete('/api/households/$householdId/members/$userId');

  Future<Household> rename(String householdId, String name) async =>
      Household.fromJson(await _api.patch('/api/households/$householdId', body: {'name': name}) as Json);

  Future<PlanInfo> plan(String householdId) async =>
      PlanInfo.fromJson(await _api.get('/api/households/$householdId/plan') as Json);

  /// Cambia la política de reparto de los gastos nuevos (solo OWNER; los ya creados no cambian).
  Future<Household> updateSplitPolicy(String householdId, String splitPolicy) async =>
      Household.fromJson(await _api.patch('/api/households/$householdId', body: {'splitPolicy': splitPolicy}) as Json);

  Future<void> leave(String householdId) => _api.post('/api/households/$householdId/leave');
}

final householdsRepositoryProvider = Provider<HouseholdsRepository>(
  (ref) => HouseholdsRepository(ref.watch(apiClientProvider)),
);

final myHouseholdsProvider = FutureProvider.autoDispose<List<Household>>((ref) {
  ref.cacheForSession();
  return ref.watch(householdsRepositoryProvider).mine();
});

final householdProvider = FutureProvider.autoDispose.family<Household, String>((ref, id) {
  ref.cacheForSession();
  return ref.watch(householdsRepositoryProvider).get(id);
});

final membersProvider = FutureProvider.autoDispose.family<List<Member>, String>((ref, householdId) {
  ref.cacheForSession();
  return ref.watch(householdsRepositoryProvider).members(householdId);
});

final planProvider = FutureProvider.autoDispose.family<PlanInfo, String>((ref, householdId) {
  ref.cacheForSession();
  return ref.watch(householdsRepositoryProvider).plan(householdId);
});

final invitationsProvider = FutureProvider.autoDispose.family<List<Invitation>, String>((ref, householdId) {
  ref.cacheForSession();
  return ref.watch(householdsRepositoryProvider).usableInvitations(householdId);
});
