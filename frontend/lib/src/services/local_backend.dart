import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'settings_controller.dart';

enum LocalBackendState {
  /// Not in use: no backend is bundled, or the app talks to another one.
  off,
  starting,
  ready,
  failed,
}

typedef StartProcess = Future<Process> Function(
  String executable,
  List<String> arguments,
  Map<String, String> environment,
);

/// Runs the backend that ships inside the desktop app (CF-1007, ADR 0015).
///
/// It is used only while the backend address is the default one and nothing
/// answers there, so a station that already runs its own backend keeps it.
/// The backend stops by itself when its stdin closes, which the OS does even if
/// this app crashes.
class LocalBackend extends ChangeNotifier {
  LocalBackend({
    required this.executable,
    Future<Directory> Function()? supportDirectory,
    StartProcess? startProcess,
    http.Client? httpClient,
    this.startTimeout = const Duration(minutes: 3),
    this.restartDelay = const Duration(seconds: 1),
  })  : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
        _startProcess = startProcess ?? _defaultStart,
        _http = httpClient ?? http.Client();

  /// The bundled backend for this build, or null when there is none (phones,
  /// web, and development builds).
  static LocalBackend? bundled() {
    if (kIsWeb) return null;
    final path = bundledExecutable(
      Platform.operatingSystem,
      Platform.resolvedExecutable,
    );
    return path != null && File(path).existsSync()
        ? LocalBackend(executable: path)
        : null;
  }

  /// Where the release build puts the backend, next to [appExecutable].
  static String? bundledExecutable(String os, String appExecutable) {
    final separator = os == 'windows' ? r'\' : '/';
    final parts = appExecutable.split(separator)..removeLast();
    switch (os) {
      case 'macos': // CeraFlaw.app/Contents/MacOS/ceraflaw
        parts
          ..removeLast()
          ..addAll(['Resources', 'backend', 'ceraflaw-backend']);
      case 'windows':
        parts.addAll(['backend', 'ceraflaw-backend.exe']);
      case 'linux':
        parts.addAll(['backend', 'ceraflaw-backend']);
      default:
        return null;
    }
    return parts.join(separator);
  }

  static Future<Process> _defaultStart(
    String executable,
    List<String> arguments,
    Map<String, String> environment,
  ) =>
      Process.start(executable, arguments, environment: environment);

  /// Give up after this many crashes in a row soon after starting.
  static const maxQuickCrashes = 3;
  static const _stableAfter = Duration(minutes: 1);

  final String executable;
  final Duration startTimeout;
  final Duration restartDelay;
  final Future<Directory> Function() _supportDirectory;
  final StartProcess _startProcess;
  final http.Client _http;

  LocalBackendState _state = LocalBackendState.off;
  String? _url;
  String? _problem;
  Process? _process;
  int _quickCrashes = 0;

  /// Changes whenever an earlier start must no longer have any effect.
  int _generation = 0;
  Future<void> _settled = Future.value();
  bool _disposed = false;

  LocalBackendState get state => _state;

  /// Address of the running backend. Kept across a restart, which reuses it.
  String? get url => _state == LocalBackendState.off ? null : _url;

  /// What went wrong, in words for the operator, when [state] is failed.
  String? get problem => _state == LocalBackendState.failed ? _problem : null;

  /// Completes when the last [use] or [restart] has worked or failed.
  Future<void> get settled => _settled;

  /// Start or stop so that the backend address [configuredUrl] works.
  Future<void> use(String configuredUrl) {
    if (configuredUrl != SettingsController.defaultBackendUrl) {
      return _settled = stop();
    }
    if (_state == LocalBackendState.starting ||
        _state == LocalBackendState.ready) {
      return _settled;
    }
    return restart();
  }

  /// Try again after a failure.
  Future<void> restart() {
    _quickCrashes = 0;
    final generation = ++_generation;
    _set(LocalBackendState.starting);
    return _settled = _begin(generation);
  }

  Future<void> _begin(int generation) async {
    await _endProcess();
    if (generation != _generation) return;
    if (await _alreadyServed()) {
      if (generation == _generation) _set(LocalBackendState.off);
      return;
    }
    if (generation == _generation) await _launch(generation);
  }

  /// Whether a CeraFlaw backend answers at the default address. Other programs
  /// may hold that port (AirPlay on macOS does), so check what answers.
  Future<bool> _alreadyServed() async {
    try {
      final response = await _http
          .get(Uri.parse('${SettingsController.defaultBackendUrl}/api/health'))
          .timeout(const Duration(seconds: 2));
      final body = jsonDecode(response.body);
      return response.statusCode == 200 &&
          body is Map &&
          body['status'] == 'ok' &&
          body['version'] is String;
    } catch (_) {
      return false;
    }
  }

  Future<void> _launch(int generation) async {
    final Process process;
    try {
      final support = await _supportDirectory();
      final data = Directory('${support.path}${Platform.pathSeparator}station');
      await data.create(recursive: true);
      if (generation != _generation) return;
      final previous = _url == null ? null : Uri.parse(_url!).port;
      process = await _startProcess(
        executable,
        ['--managed', data.path],
        // Same address after a crash, so open screens recover by themselves.
        {if (previous != null) 'CERAFLAW_PORT': '$previous'},
      );
    } catch (e) {
      if (generation == _generation) {
        _fail('The built-in backend could not be started. Reinstall CeraFlaw, '
            'or enter the address of another backend in Settings. ($e)');
      }
      return;
    }
    if (generation != _generation) {
      unawaited(_end(process));
      return;
    }
    _process = process;
    final uptime = Stopwatch()..start();
    final answered = Completer<void>();
    // Drained and dropped: the backend keeps its own log file.
    process.stderr.listen((_) {}, onError: (_) {});
    process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) {
      if (answered.isCompleted || generation != _generation) return;
      final message = _parse(line);
      switch (message?['event']) {
        case 'ready':
          _url = message!['url'] as String;
          _set(LocalBackendState.ready);
          answered.complete();
        case 'already_running':
          _fail('CeraFlaw is already open on this computer. Use that window, '
              'or close it and try again.');
          answered.complete();
        case 'failed':
          _fail('The built-in backend could not start: ${message!['error']}');
          answered.complete();
      }
    }, onError: (_) {});
    unawaited(process.exitCode.then((code) {
      if (identical(_process, process)) _process = null;
      if (generation != _generation) return;
      if (_state == LocalBackendState.failed) return;
      _onCrash(generation, code, uptime.elapsed);
      if (!answered.isCompleted) answered.complete();
    }));
    await answered.future.timeout(startTimeout, onTimeout: () {
      if (generation != _generation) return;
      _fail('The built-in backend did not start in time. Try again, or restart '
          'the computer.');
      unawaited(_endProcess());
    });
  }

  static Map<String, dynamic>? _parse(String line) {
    try {
      final value = jsonDecode(line);
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null; // a library printed something
    }
  }

  void _onCrash(int generation, int code, Duration uptime) {
    _quickCrashes = uptime < _stableAfter ? _quickCrashes + 1 : 1;
    if (_quickCrashes >= maxQuickCrashes) {
      _fail('The built-in backend keeps stopping (code $code). Try again, or '
          'restart the computer.');
      return;
    }
    // The old port may be the reason it cannot start.
    if (_quickCrashes > 1) _url = null;
    _set(LocalBackendState.starting);
    _settled = Future.delayed(restartDelay, () async {
      if (generation == _generation) await _launch(generation);
    });
  }

  /// Stop the backend and wait until it has released the camera.
  Future<void> stop() async {
    _generation++;
    _url = null;
    await _endProcess();
    _set(LocalBackendState.off);
  }

  Future<void> _endProcess() async {
    final process = _process;
    _process = null;
    if (process != null) await _end(process);
  }

  static Future<void> _end(Process process) async {
    try {
      await process.stdin.close();
    } catch (_) {
      // It is already gone.
    }
    await process.exitCode.timeout(const Duration(seconds: 8), onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return process.exitCode;
    });
  }

  void _fail(String message) {
    _problem = message;
    _set(LocalBackendState.failed);
  }

  void _set(LocalBackendState value) {
    _state = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_endProcess());
    super.dispose();
  }
}
