import '../api/api_client.dart';
import '../database/local_database.dart';
import '../demo/demo_mode.dart';

class CalendarSyncService {
  CalendarSyncService({
    required ApiClient api,
    required LocalDatabase localDatabase,
  })  : _api = api,
        _localDatabase = localDatabase;

  final ApiClient _api;
  final LocalDatabase _localDatabase;

  Future<Map<String, dynamic>> loadOverview({
    required String companyId,
    required String accessToken,
    required DateTime from,
    required DateTime to,
  }) async {
    final localOnly = DemoMode.isDemoToken(accessToken) ||
        DemoMode.isDemoCompany(companyId);

    if (!localOnly) {
      await syncPending(companyId: companyId, accessToken: accessToken);
      try {
        final overview = await _api.getCalendarOverview(
          bearerToken: accessToken,
          from: from,
          to: to,
        );
        final items = (overview['items'] as List<dynamic>? ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList(growable: false);
        await _localDatabase.mergeCalendarOverview(
          companyId: companyId,
          from: from,
          to: to,
          items: items,
        );
        return overview;
      } on ApiException {
        // Keep the calendar available from its last synchronized local copy.
      }
    }

    final items = await _localDatabase.getCalendarItems(
      companyId: companyId,
      from: from,
      to: to,
    );
    return {
      'items': items,
      'summary': _localSummary(items),
      'offline': !localOnly,
    };
  }

  Future<void> syncPending({
    required String companyId,
    required String accessToken,
  }) async {
    if (DemoMode.isDemoToken(accessToken) ||
        DemoMode.isDemoCompany(companyId)) {
      return;
    }

    final pending = await _localDatabase.getPendingCalendarEvents(
      companyId: companyId,
    );

    for (final item in pending) {
      final id = item['id']?.toString();
      if (id == null || id.isEmpty) continue;

      final syncStatus = item['_syncStatus']?.toString() ?? '';
      final revision = (item['revision'] as num?)?.toInt() ?? 0;

      try {
        if (syncStatus == 'PendingDelete') {
          await _api.deleteCalendarEvent(
            bearerToken: accessToken,
            eventId: id,
            revision: revision,
          );
          await _localDatabase.markCalendarEventDeletedSynced(
            companyId: companyId,
            eventId: id,
          );
          continue;
        }

        final payload = Map<String, dynamic>.from(item)
          ..remove('_syncStatus');
        final serverItem = await _api.upsertCalendarEvent(
          bearerToken: accessToken,
          eventId: id,
          payload: payload,
        );
        await _localDatabase.markCalendarEventSynced(
          companyId: companyId,
          eventId: id,
          serverItem: serverItem,
        );
      } on ApiException catch (error) {
        await _localDatabase.markCalendarEventSyncError(
          companyId: companyId,
          eventId: id,
          error: error.message,
        );
      }
    }
  }

  Map<String, dynamic> _localSummary(List<Map<String, dynamic>> items) {
    final active = items.where((item) =>
        item['sourceType'] == 'User' &&
        item['isDeleted'] != true &&
        item['status'] != 'Cancelled');
    final commitments = active.where((item) =>
        item['type'] == 'FinancialCommitment' &&
        item['status'] == 'Open');
    final today = DateTime.now();
    final todayKey = _dateOnly(today);

    List<Map<String, dynamic>> totalsFor(
      Iterable<Map<String, dynamic>> source,
      String direction,
    ) {
      final totals = <String, num>{};
      for (final item in source.where(
        (item) => item['financialDirection'] == direction,
      )) {
        final currency = item['currencyCode']?.toString() ?? 'IRR';
        totals[currency] = (totals[currency] ?? 0) +
            ((item['amount'] as num?) ?? 0);
      }
      return totals.entries
          .map((entry) => <String, dynamic>{
                'currencyCode': entry.key,
                'amount': entry.value,
              })
          .toList(growable: false);
    }

    return {
      'eventCount': items.where((item) => item['isDeleted'] != true).length,
      'openTasks': active
          .where((item) =>
              item['type'] == 'Task' && item['status'] == 'Open')
          .length,
      'overdueCommitments': commitments
          .where((item) =>
              (item['eventDate']?.toString() ?? '9999-12-31')
                  .compareTo(todayKey) < 0)
          .length,
      'plannedIncoming': totalsFor(commitments, 'Incoming'),
      'plannedOutgoing': totalsFor(commitments, 'Outgoing'),
      'actualReceipts': totalsFor(
        items.where((item) => item['sourceType'] == 'TreasuryTransaction'),
        'Incoming',
      ),
      'actualPayments': totalsFor(
        items.where((item) => item['sourceType'] == 'TreasuryTransaction'),
        'Outgoing',
      ),
    };
  }

  String _dateOnly(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
