import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/money/money.dart';
import '../../../core/providers.dart';
import '../../../core/ui/dates.dart';
import '../../auth/session_controller.dart';

class MemberBalance {
  const MemberBalance({required this.userId, required this.active, required this.balance});

  factory MemberBalance.fromJson(Json json) => MemberBalance(
    userId: json['userId'] as String,
    active: json['active'] as bool,
    balance: Money.fromJson(json['balance']),
  );

  final String userId;

  /// `false` si ya no es miembro (sus deudas siguen contando).
  final bool active;

  /// Positivo: le deben; negativo: debe.
  final Decimal balance;
}

class Balances {
  const Balances({required this.currency, required this.members, required this.settled});

  factory Balances.fromJson(Json json) => Balances(
    currency: json['currency'] as String,
    members: (json['members'] as List).map((m) => MemberBalance.fromJson(m as Json)).toList(),
    settled: json['settled'] as bool,
  );

  final String currency;
  final List<MemberBalance> members;
  final bool settled;
}

class Transfer {
  const Transfer({required this.fromUserId, required this.toUserId, required this.amount});

  factory Transfer.fromJson(Json json) => Transfer(
    fromUserId: json['fromUserId'] as String,
    toUserId: json['toUserId'] as String,
    amount: Money.fromJson(json['amount']),
  );

  final String fromUserId;
  final String toUserId;
  final Decimal amount;
}

/// Pago ya hecho por fuera de la app y anotado en ella.
class Settlement {
  const Settlement({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.amount,
    required this.currency,
    required this.date,
    required this.createdBy,
    this.note,
  });

  factory Settlement.fromJson(Json json) => Settlement(
    id: json['id'] as String,
    fromUserId: json['fromUserId'] as String,
    toUserId: json['toUserId'] as String,
    amount: Money.fromJson(json['amount']),
    currency: json['currency'] as String,
    date: Dates.fromApi(json['date'] as String),
    createdBy: json['createdBy'] as String,
    note: json['note'] as String?,
  );

  final String id;
  final String fromUserId;
  final String toUserId;
  final Decimal amount;
  final String currency;
  final DateTime date;
  final String createdBy;
  final String? note;

  /// Quien lo registró y las dos partes; además, cualquier propietario del hogar.
  bool involves(String? userId) => userId == createdBy || userId == fromUserId || userId == toUserId;
}

class SettlementPage {
  const SettlementPage({required this.items, required this.page, required this.totalPages});

  final List<Settlement> items;
  final int page;
  final int totalPages;

  bool get hasMore => page + 1 < totalPages;
}

class BalancesRepository {
  BalancesRepository(this._api);

  final ApiClient _api;

  Future<Balances> balances(String householdId) async =>
      Balances.fromJson(await _api.get('/api/households/$householdId/balances') as Json);

  Future<List<Transfer>> suggested(String householdId) async {
    final json = await _api.get('/api/households/$householdId/settlements/suggested') as Json;
    return (json['transfers'] as List).map((t) => Transfer.fromJson(t as Json)).toList();
  }

  /// Registra un pago ya hecho por fuera de la app (la app no mueve dinero).
  Future<void> settle(String householdId, Transfer transfer, DateTime date, {String? note}) => _api.post(
    '/api/households/$householdId/settlements',
    body: {
      'fromUserId': transfer.fromUserId,
      'toUserId': transfer.toUserId,
      'amount': Money.toJson(transfer.amount),
      'date': Dates.toApi(date),
      if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
    },
  );

  Future<SettlementPage> settlements(String householdId, {int page = 0}) async {
    final json = await _api.get('/api/households/$householdId/settlements', query: {'page': page, 'size': 30}) as Json;
    return SettlementPage(
      items: (json['content'] as List).map((s) => Settlement.fromJson(s as Json)).toList(),
      page: json['page'] as int,
      totalPages: json['totalPages'] as int,
    );
  }

  /// Los pagos no se editan: se anulan y se registran de nuevo.
  Future<void> deleteSettlement(String householdId, String settlementId) =>
      _api.delete('/api/households/$householdId/settlements/$settlementId');
}

final balancesRepositoryProvider = Provider<BalancesRepository>(
  (ref) => BalancesRepository(ref.watch(apiClientProvider)),
);

final balancesProvider = FutureProvider.autoDispose.family<Balances, String>((ref, householdId) {
  ref.cacheForSession();
  return ref.watch(balancesRepositoryProvider).balances(householdId);
});

final suggestedTransfersProvider = FutureProvider.autoDispose.family<List<Transfer>, String>((ref, householdId) {
  ref.cacheForSession();
  return ref.watch(balancesRepositoryProvider).suggested(householdId);
});

final settlementsProvider = FutureProvider.autoDispose.family<SettlementPage, String>((ref, householdId) {
  ref.cacheForSession();
  return ref.watch(balancesRepositoryProvider).settlements(householdId);
});

/// Tras registrar o anular un pago cambia todo lo que depende de él.
void invalidateBalances(WidgetRef ref, String householdId) => ref
  ..invalidate(balancesProvider(householdId))
  ..invalidate(suggestedTransfersProvider(householdId))
  ..invalidate(settlementsProvider(householdId));
