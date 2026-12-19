import 'dart:async';

import 'package:ceraflaw/src/api/ceraflaw_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'helpers.dart';

/// Client coverage for endpoints wired after Sprint 1: health details,
/// record corrections, batch merge, alerts, server notes and history purge.
void main() {
  late FakeBackend backend;
  late CeraFlawApi api;

  setUp(() {
    backend = FakeBackend();
    api = CeraFlawApi(baseUrl: 'http://test:5000', client: backend.client);
  });

  Matcher apiError(int status, [String? text]) => throwsA(isA<ApiException>()
      .having((e) => e.statusCode, 'statusCode', status)
      .having((e) => e.isNetworkError, 'isNetworkError', isFalse)
      .having((e) => e.message, 'message',
          text == null ? isNotEmpty : contains(text)));

  group('errors', () {
    test('offline is a network error', () async {
      backend.online = false;
      await expectLater(
        api.health(),
        throwsA(isA<ApiException>()
            .having((e) => e.isNetworkError, 'isNetworkError', isTrue)
            .having((e) => e.message, 'message', contains('Cannot reach'))),
      );
    });

    test('a timeout says no answer came back', () async {
      final slow = CeraFlawApi(
        baseUrl: 'http://10.0.0.9:5000',
        client: MockClient((_) => Future.error(TimeoutException('slow'))),
      );
      await expectLater(
        slow.health(),
        throwsA(isA<ApiException>()
            .having((e) => e.isNetworkError, 'isNetworkError', isTrue)
            .having((e) => e.message, 'message',
                allOf(contains('Cannot reach'), contains('no answer')))),
      );
    });
  });

  test('health reports version, model and station', () async {
    final health = await api.health();
    expect(health.ok, isTrue);
    expect(health.version, '1.0.0');
    expect(health.activeModel, 'model_n.pt');
    expect(health.station, 'station-1');
    expect(health.serverTime, isNotNull);
    expect(backend.calls.last, 'GET /api/health');
  });

  group('record corrections', () {
    setUp(() {
      backend.history.add(historyRow(
        id: 7,
        batchId: 'B-1',
        verdict: 'PASS',
        aiVerdict: 'REVIEW',
      )
        ..['resolved_at'] = '2026-12-19T11:00:00+00:00'
        ..['resolved_by'] = 'Dilani');
    });

    test('reopen a resolved REVIEW', () async {
      final row = await api.reopenInspection(7,
          reason: 'Second look', reopenedBy: 'Dilani');
      expect(row.verdict, 'REVIEW');
      expect(row.resolvedAt, isNull);
      expect(backend.calls.last, 'POST /api/inspections/7/reopen');
    });

    test('reopen needs a reason and cannot reopen twice', () async {
      expect(() => api.reopenInspection(7, reason: ' ', reopenedBy: 'D'),
          apiError(400, 'required'));
      await api.reopenInspection(7, reason: 'Again', reopenedBy: 'D');
      expect(() => api.reopenInspection(7, reason: 'Again', reopenedBy: 'D'),
          apiError(409));
    });

    test('move a record to another batch', () async {
      final row = await api.correctBatch(7,
          batchId: ' b-2 ', correctedBy: 'Kasun', reason: 'Typo');
      expect(row.batchId, 'B-2');
      expect(backend.corrections.single['old_batch_id'], 'B-1');
      expect(() => api.correctBatch(7, batchId: 'B-3', correctedBy: ''),
          apiError(400, 'corrected_by'));
    });

    test('mark a record as demo and back', () async {
      expect((await api.setDemo(7, isDemo: true)).isDemo, isTrue);
      expect((await api.setDemo(7, isDemo: false)).isDemo, isFalse);
    });

    test('unknown record is 404', () async {
      expect(() => api.setDemo(99, isDemo: true), apiError(404));
    });
  });

  test('merge batches moves every record', () async {
    backend.history
      ..add(historyRow(id: 1, batchId: 'OLD'))
      ..add(historyRow(id: 2, batchId: 'OLD'))
      ..add(historyRow(id: 3, batchId: 'KEEP'));
    final result = await api.mergeBatches(
        source: 'old', target: 'new', correctedBy: 'Kasun');
    expect(result.source, 'OLD');
    expect(result.target, 'NEW');
    expect(result.merged, 2);
    expect(() => api.mergeBatches(source: 'A', target: 'B', correctedBy: ''),
        apiError(400, 'corrected_by'));
  });

  group('alerts', () {
    test('read, change and reset alert rules', () async {
      final rules = await api.alertRules();
      expect(rules.enabled, isTrue);
      expect(rules.batchFailRatePct, 20.0);
      expect(rules.customised, isFalse);

      final changed = await api.updateAlertRules({'line_defect_limit': 8});
      expect(changed.lineDefectLimit, 8);
      expect(changed.customised, isTrue);

      final reset = await api.resetAlertRules();
      expect(reset.lineDefectLimit, 5);
      expect(reset.customised, isFalse);
    });

    test('invalid alert rules are rejected with the backend message', () async {
      expect(() => api.updateAlertRules({'batch_fail_rate_pct': 0}),
          apiError(400, 'batch_fail_rate_pct'));
      expect(() => api.updateAlertRules({'nope': 1}), apiError(400, 'nope'));
      expect(() => api.updateAlertRules({}), apiError(400));
    });

    test('list, filter and acknowledge alerts', () async {
      backend.alerts.addAll([
        {
          'id': 2,
          'rule': 'batch_fail_rate',
          'severity': 'critical',
          'message': 'Batch B-1 fail rate 40%',
          'batch_id': 'B-1',
          'created_at': '2026-12-19T10:00:00+00:00',
        },
        {
          'id': 1,
          'rule': 'crack',
          'severity': 'warning',
          'message': 'Crack on line',
          'batch_id': 'B-2',
          'created_at': '2026-12-19T09:00:00+00:00',
          'acknowledged_at': '2026-12-19T09:05:00+00:00',
          'acknowledged_by': 'Nimal',
        },
      ]);
      final all = await api.alerts();
      expect(all.alerts.map((a) => a.id), [2, 1]);
      expect(all.unacknowledgedCount, 1);

      final open = await api.alerts(acknowledged: false);
      expect(open.alerts.single.severity, 'critical');
      expect(open.alerts.single.acknowledged, isFalse);

      final byRule = await api.alerts(rule: 'crack', severity: 'warning');
      expect(byRule.alerts.single.id, 1);

      final paged = await api.alerts(limit: 1, offset: 1);
      expect(paged.alerts.single.id, 1);

      final acked = await api.acknowledgeAlert(2,
          acknowledgedBy: 'Dilani', comment: 'Line stopped');
      expect(acked.acknowledged, isTrue);
      expect(acked.acknowledgedBy, 'Dilani');
      expect(acked.ackComment, 'Line stopped');
      expect((await api.alerts()).unacknowledgedCount, 0);

      expect(() => api.acknowledgeAlert(2, acknowledgedBy: 'D'), apiError(409));
      expect(() => api.acknowledgeAlert(9, acknowledgedBy: 'D'), apiError(404));
      expect(() => api.acknowledgeAlert(1, acknowledgedBy: ' '),
          apiError(400, 'acknowledged_by'));
    });
  });

  group('server notes', () {
    test('add, list by batch and delete', () async {
      final note = await api.addServerNote(
        title: 'Glaze line',
        message: 'Check nozzle 3',
        author: 'Nimal',
        batchId: 'B-1',
        carryOver: true,
      );
      expect(note.id, 1);
      expect(note.carryOver, isTrue);
      await api.addServerNote(
          title: 'Other', message: 'Different batch', author: 'Nimal');

      final forBatch = await api.serverNotes(batchId: 'B-1');
      expect(forBatch.single.title, 'Glaze line');
      expect(forBatch.single.author, 'Nimal');

      await api.deleteServerNote(note.id);
      expect(await api.serverNotes(batchId: 'B-1'), isEmpty);
      expect(() => api.deleteServerNote(note.id), apiError(404));
    });

    test('a note needs a title, message and author', () async {
      expect(() => api.addServerNote(title: '', message: 'm', author: 'a'),
          apiError(400, 'title and message'));
      expect(() => api.addServerNote(title: 't', message: 'm', author: ''),
          apiError(400, 'author'));
    });
  });

  group('clear history', () {
    test('refused unless the backend allows purging', () async {
      backend.history.add(historyRow());
      expect(() => api.clearHistory(), apiError(403, 'CERAFLAW_ALLOW_PURGE'));
      expect(backend.history, isNotEmpty);
    });

    test('exports then deletes when allowed', () async {
      backend
        ..allowPurge = true
        ..history.addAll([historyRow(id: 1), historyRow(id: 2)]);
      final result = await api.clearHistory();
      expect(result.deleted, 2);
      expect(result.exported, contains('history-before-purge'));
      expect(backend.history, isEmpty);
    });
  });

  group('export history csv', () {
    test('accepts valid verdict filter and rejects invalid verdict', () async {
      final csv = await api.exportHistoryCsv(
        verdict: 'FAIL',
        batchId: 'B-42',
        includeDemo: true,
        includeDeleted: true,
      );
      expect(csv, contains('batch_id'));
      expect(backend.calls.last, 'GET /api/history/export');
      expect(() => api.exportHistoryCsv(verdict: 'INVALID'), apiError(400));
    });
  });
}
