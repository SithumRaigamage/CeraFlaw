import 'dart:typed_data';

import 'package:ceraflaw/src/api/ceraflaw_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late FakeBackend backend;
  late CeraFlawApi api;

  setUp(() {
    backend = FakeBackend();
    api = CeraFlawApi(baseUrl: 'http://test:5000/', client: backend.client);
  });

  test('strips trailing slash from base url', () {
    expect(api.baseUrl, 'http://test:5000');
  });

  test('start, status, stop and history round trip', () async {
    final started = await api.startDetection(
        batchId: 'B1', tileSize: '60x60', operator: 'Nimal');
    expect(started.running, isTrue);
    backend.counts['surface_defect_count'] = 4;
    final status = await api.status();
    expect(status.counts.surfaceDefect, 4);
    await api.stopDetection();
    final history = await api.history();
    expect(history.single.batchId, 'B1');
    expect(history.single.counts.total, 4);
  });

  test('error message from the backend is surfaced', () async {
    await api.startDetection(
        batchId: 'B1', tileSize: '60x60', operator: 'Nimal');
    expect(
      () => api.startDetection(
          batchId: 'B1', tileSize: '60x60', operator: 'Nimal'),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', 'Detection is already running')
          .having((e) => e.statusCode, 'statusCode', 409)),
    );
  });

  test('offline backend gives a friendly error and unhealthy status', () async {
    backend.online = false;
    expect(await api.isHealthy(), isFalse);
    expect(
        () => api.status(),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Cannot reach'))));
  });

  test('missing frame returns null', () async {
    expect(await api.latestFrame(), isNull);
  });

  test('line run reports live verdict, alert and final verdict', () async {
    await api.startDetection(
        batchId: 'B2', tileSize: '60x60', operator: 'Nimal');
    var status = await api.status();
    expect(status.liveVerdict, 'PASS');
    expect(status.alert, isFalse);
    expect((await api.history()).single.isRunning, isTrue);

    backend.counts['edge_chipping_count'] = 5;
    status = await api.status();
    expect(status.liveVerdict, 'FAIL');
    expect(status.alert, isTrue);
    expect(status.runFailDefects, 5);

    final stopped = await api.stopDetection();
    expect(stopped.verdict, 'FAIL');
    final run = (await api.history()).single;
    expect(run.status, 'completed');
    expect(run.verdict, 'FAIL');
  });

  test('summary separates REVIEW, FAIL, INCOMPLETE and running', () async {
    backend.history.addAll([
      historyRow(id: 1, verdict: 'PASS', edge: 0),
      historyRow(id: 2, verdict: 'REVIEW'),
      historyRow(id: 3, verdict: 'FAIL'),
      historyRow(id: 4, verdict: 'INCOMPLETE', status: 'incomplete'),
      historyRow(id: 5, verdict: 'INCOMPLETE', status: 'running'),
    ]);
    final s = await api.analyticsSummary();
    expect(s.passCount, 1);
    expect(s.reviewCount, 1);
    expect(s.failCount, 1);
    expect(s.incompleteCount, 1);
    expect(s.runningCount, 1);
    expect(s.passRate, 50.0);
  });

  test('resolve an open REVIEW keeps the AI verdict', () async {
    backend.history.add(historyRow(id: 7, verdict: 'REVIEW'));
    final resolved = await api.resolveInspection(7,
        verdict: 'PASS', reason: 'Glaze vein', resolvedBy: 'Ana');
    expect(resolved.verdict, 'PASS');
    expect(resolved.aiVerdict, 'REVIEW');
    expect(resolved.resolvedBy, 'Ana');
    expect(resolved.isResolved, isTrue);
    expect(resolved.isOpenReview, isFalse);
    expect((await api.inspection(7)).resolutionReason, 'Glaze vein');

    expect(
      () => api.resolveInspection(7,
          verdict: 'FAIL', reason: 'again', resolvedBy: 'Ana'),
      throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409)),
    );
  });

  test('history can filter by verdict', () async {
    backend.history.addAll([
      historyRow(id: 1, verdict: 'PASS', edge: 0),
      historyRow(id: 2, verdict: 'REVIEW'),
    ]);
    final reviews = await api.history(verdict: 'REVIEW');
    expect(reviews.single.id, 2);
    expect(backend.calls.last, 'GET /api/history');
  });

  test('thresholds read, update, reject while running, and reset', () async {
    final t = await api.thresholds();
    expect(t.fail, 0.6);
    expect(t.customised, isFalse);

    final updated =
        await api.updateThresholds(t.copyWith(fail: 0.7).changesFrom(t));
    expect(updated.fail, 0.7);
    expect(updated.customised, isTrue);

    await api.startDetection(
        batchId: 'B3', tileSize: '60x60', operator: 'Nimal');
    expect(
      () => api.updateThresholds({'review': 0.5}),
      throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409)),
    );
    await api.stopDetection();

    final reset = await api.resetThresholds();
    expect(reset.fail, 0.6);
    expect(reset.customised, isFalse);
  });

  test('thresholds toJson sends only editable fields', () async {
    final t = await api.thresholds();
    expect(
        t.toJson().keys,
        unorderedEquals([
          'detection',
          'review',
          'fail',
          'crack_always_fails',
          'run_fail_defects'
        ]));
    expect(t.copyWith(review: 0.7).isValid, isFalse);
    expect(t.copyWith(fail: 0.7).changesFrom(t), {'fail': 0.7});
    expect(t.changesFrom(t), isEmpty);
  });

  test('start sends the operator and requires one', () async {
    await api.startDetection(
        batchId: 'B1', tileSize: '60x60', operator: 'Nimal');
    expect(backend.lastOperator, 'Nimal');
    expect(backend.history.single['operator'], 'Nimal');
    await api.stopDetection();
    expect(
      () => api.startDetection(batchId: 'B1', tileSize: '60x60', operator: ' '),
      throwsA(isA<ApiException>()
          .having((e) => e.statusCode, 'statusCode', 400)
          .having((e) => e.message, 'message', 'operator is required')),
    );
  });

  test('tile size mismatch asks for confirmation and can be confirmed',
      () async {
    await api.startDetection(
        batchId: 'B9', tileSize: '60x60', operator: 'Nimal');
    await api.stopDetection();
    await expectLater(
      api.startDetection(batchId: 'B9', tileSize: '30x30', operator: 'Nimal'),
      throwsA(isA<ApiException>()
          .having((e) => e.statusCode, 'statusCode', 409)
          .having((e) => e.code, 'code', 'tile_size_mismatch')),
    );
    final confirmed = await api.startDetection(
        batchId: 'B9',
        tileSize: '30x30',
        operator: 'Nimal',
        confirmTileSize: true);
    expect(confirmed.running, isTrue);
  });

  test('inspect image sends operator and parses a RETAKE response', () async {
    backend.retakeNext = true;
    final result = await api.inspectImage(
      imageBytes: Uint8List.fromList([1, 2, 3]),
      operator: 'Nimal',
    );
    expect(backend.lastOperator, 'Nimal');
    expect(result.verdict, 'RETAKE');
    expect(result.isRetake, isTrue);
    expect(result.saved, isFalse);
    expect(result.inspectionId, isNull);
    expect(result.reason, contains('blurred'));
    expect(result.quality?['ok'], isFalse);

    expect(
      () => api.inspectImage(imageBytes: Uint8List.fromList([1]), operator: ''),
      throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 400)),
    );
  });
}
