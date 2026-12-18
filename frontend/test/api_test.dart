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
    final started = await api.startDetection(batchId: 'B1', tileSize: '60x60');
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
    await api.startDetection(batchId: 'B1', tileSize: '60x60');
    expect(
      () => api.startDetection(batchId: 'B1', tileSize: '60x60'),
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
}
