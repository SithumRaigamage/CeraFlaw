import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ceraflaw/src/services/local_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

const _default = 'http://127.0.0.1:5000';

/// A backend process that says what the test tells it to.
class FakeProcess implements Process {
  final _out = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;

  void say(Map<String, Object?> message) =>
      _out.add(utf8.encode('${jsonEncode(message)}\n'));
  void ready([String url = 'http://127.0.0.1:6001']) =>
      say({'event': 'ready', 'url': url, 'version': '1.1.0'});
  void print(String text) => _out.add(utf8.encode('$text\n'));
  void die([int code = 1]) {
    if (!_exit.isCompleted) _exit.complete(code);
  }

  bool get stopped => _exit.isCompleted;

  @override
  Stream<List<int>> get stdout => _out.stream;
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  Future<int> get exitCode => _exit.future;
  @override
  late final IOSink stdin = _ClosingSink(() => die(0));
  @override
  int get pid => 1;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    die(-9);
    return true;
  }
}

/// Closing stdin is how the app asks the backend to stop.
class _ClosingSink implements IOSink {
  _ClosingSink(this._onClose);
  final void Function() _onClose;
  @override
  Future<void> close() async => _onClose();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class Harness {
  Harness({http.Client? httpClient, Duration? startTimeout}) {
    backend = LocalBackend(
      executable: '/app/backend/ceraflaw-backend',
      supportDirectory: () async => _dir,
      httpClient: httpClient ??
          MockClient((_) async => throw const SocketException('refused')),
      startTimeout: startTimeout ?? const Duration(seconds: 5),
      restartDelay: Duration.zero,
      startProcess: (executable, arguments, environment) async {
        if (startError case final error?) throw error;
        final process = FakeProcess();
        processes.add(process);
        this.arguments.add(arguments);
        environments.add(environment);
        onStart?.call(process);
        return process;
      },
    );
  }

  final _dir = Directory.systemTemp.createTempSync('ceraflaw_backend');
  late final LocalBackend backend;
  final processes = <FakeProcess>[];
  final arguments = <List<String>>[];
  final environments = <Map<String, String>>[];
  void Function(FakeProcess)? onStart;
  Object? startError;
}

Future<void> until(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(condition(), isTrue);
}

void main() {
  test('finds the backend inside each desktop release', () {
    String? find(String os, String app) =>
        LocalBackend.bundledExecutable(os, app);
    expect(
      find('macos', '/Applications/ceraflaw.app/Contents/MacOS/ceraflaw'),
      '/Applications/ceraflaw.app/Contents/Resources/backend/ceraflaw-backend',
    );
    expect(find('windows', r'C:\CeraFlaw\ceraflaw.exe'),
        r'C:\CeraFlaw\backend\ceraflaw-backend.exe');
    expect(find('linux', '/opt/ceraflaw/ceraflaw'),
        '/opt/ceraflaw/backend/ceraflaw-backend');
    expect(find('ios', '/var/app/Runner'), isNull);
  });

  test('starts, ignores other output and reports the address', () async {
    final h = Harness()
      ..onStart = (p) => p
        ..print('Downloading font...')
        ..ready();
    await h.backend.use(_default);
    expect(h.backend.state, LocalBackendState.ready);
    expect(h.backend.url, 'http://127.0.0.1:6001');
    expect(h.arguments.single.first, '--managed');
    expect(Directory(h.arguments.single.last).existsSync(), isTrue);
  });

  test('leaves a station that already runs a backend alone', () async {
    final h = Harness(
        httpClient: MockClient((_) async =>
            http.Response('{"status": "ok", "version": "1.1.0"}', 200)));
    await h.backend.use(_default);
    expect(h.backend.state, LocalBackendState.off);
    expect(h.backend.url, isNull);
    expect(h.processes, isEmpty);
  });

  for (final (name, response) in [
    ('AirPlay', http.Response('', 403)),
    ('another web server', http.Response('<html></html>', 200)),
    ('another JSON service', http.Response('{"status": "ok"}', 200)),
  ]) {
    test('starts when $name holds the default port', () async {
      final h = Harness(httpClient: MockClient((_) async => response))
        ..onStart = (p) => p.ready();
      await h.backend.use(_default);
      expect(h.backend.state, LocalBackendState.ready);
    });
  }

  test('is not used with another backend address, and stops when one is set',
      () async {
    final h = Harness()..onStart = (p) => p.ready();
    await h.backend.use('http://192.168.1.20:5000');
    expect(h.processes, isEmpty);
    await h.backend.use(_default);
    await h.backend.use('http://192.168.1.20:5000');
    expect(h.processes.single.stopped, isTrue);
    expect(h.processes.single.killed, isFalse);
    expect(h.backend.state, LocalBackendState.off);
    expect(h.backend.url, isNull);
  });

  test('restarts after a crash on the same port', () async {
    final h = Harness()..onStart = (p) => p.ready();
    await h.backend.use(_default);
    h.processes.first.die();
    await until(() => h.processes.length == 2);
    await until(() => h.backend.state == LocalBackendState.ready);
    expect(h.environments.last['CERAFLAW_PORT'], '6001');
  });

  test('gives up after repeated crashes, and can be retried', () async {
    final h = Harness()..onStart = (p) => p.die(7);
    await h.backend.use(_default);
    await until(() => h.backend.state == LocalBackendState.failed);
    expect(h.processes, hasLength(LocalBackend.maxQuickCrashes));
    expect(h.backend.problem, contains('code 7'));
    h.onStart = (p) => p.ready();
    await h.backend.restart();
    expect(h.backend.state, LocalBackendState.ready);
    expect(h.backend.problem, isNull);
  });

  test('explains a second window, a failed start and a missing file', () async {
    final h = Harness()
      ..onStart = (p) => p
        ..say({'event': 'already_running'})
        ..die(3);
    await h.backend.use(_default);
    expect(h.backend.problem, contains('already open'));
    h.onStart = (p) => p.say({'event': 'failed', 'error': 'bad CERAFLAW_PORT'});
    await h.backend.restart();
    expect(h.backend.problem, contains('bad CERAFLAW_PORT'));
    h.startError = const ProcessException('x', [], 'No such file');
    await h.backend.restart();
    expect(h.backend.problem, contains('Reinstall'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(h.processes, hasLength(2), reason: 'none of these are crashes');
  });

  test('a backend that never answers is stopped', () async {
    final h = Harness(startTimeout: const Duration(milliseconds: 30));
    await h.backend.use(_default);
    expect(h.backend.problem, contains('in time'));
    await until(() => h.processes.single.stopped);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(h.processes, hasLength(1));
  });

  test('stopping while it starts leaves nothing running', () async {
    final h = Harness();
    unawaited(h.backend.use(_default));
    await until(() => h.processes.isNotEmpty);
    await h.backend.stop();
    h.processes.single.ready();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(h.processes.single.stopped, isTrue);
    expect(h.backend.state, LocalBackendState.off);
  });

  for (final (name, size) in [('phone', phoneSize), ('desktop', desktopSize)]) {
    testWidgets('the app waits for the backend, then uses it ($name)',
        (tester) async {
      final fake = StubBackend();
      final server = FakeBackend();
      await pumpApp(tester, size: size, backend: server, localBackend: fake);
      expect(find.byKey(const ValueKey('launch-message')), findsOneWidget);
      expect(server.calls, isEmpty);

      fake.become(LocalBackendState.ready);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('launch-message')), findsNothing);
      expect(find.byKey(const ValueKey('dashboard-hero')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed start is explained and can be retried ($name)',
        (tester) async {
      final fake = StubBackend();
      final server = FakeBackend()..online = false;
      await pumpApp(tester, size: size, backend: server, localBackend: fake);
      fake.become(LocalBackendState.failed, problem: 'Already open.');
      await tester.pumpAndSettle();
      expect(find.text('Already open.'), findsOneWidget);

      server.online = true;
      await tester.tap(find.byKey(const ValueKey('offline-retry')));
      await tester.pumpAndSettle();
      expect(fake.restarts, 1);
      expect(find.byKey(const ValueKey('dashboard-hero')), findsOneWidget);
      expect(find.text('Already open.'), findsNothing);
    });
  }
}

/// A [LocalBackend] whose state the widget test sets directly.
class StubBackend extends ChangeNotifier implements LocalBackend {
  @override
  LocalBackendState state = LocalBackendState.starting;
  @override
  String? problem;
  int restarts = 0;

  void become(LocalBackendState value, {String? problem}) {
    state = value;
    this.problem = problem;
    notifyListeners();
  }

  @override
  String? get url =>
      state == LocalBackendState.ready ? 'http://127.0.0.1:6001' : null;
  @override
  Future<void> get settled async {}
  @override
  Future<void> use(String configuredUrl) async {}
  @override
  Future<void> restart() async {
    restarts++;
    become(LocalBackendState.ready);
  }

  @override
  Future<void> stop() async => become(LocalBackendState.off);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
