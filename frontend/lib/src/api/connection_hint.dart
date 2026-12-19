import 'package:flutter/foundation.dart';

/// Why a backend address is likely not to work on this device, or null when
/// nothing looks wrong. Pure so it can be tested for every platform.
///
/// [pageScheme] is the scheme the web app itself was loaded with (`Uri.base`)
/// and only matters when [isWeb] is true.
String? connectionHint(
  String baseUrl, {
  required TargetPlatform platform,
  required bool isWeb,
  String pageScheme = 'http',
}) {
  final url = baseUrl.trim();
  if (url.isEmpty) {
    return 'Enter the backend address, for example '
        'http://192.168.1.20:5050.';
  }
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return 'Start the address with http:// or https://, for example '
        'http://192.168.1.20:5050.';
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    return 'Use an http:// or https:// address.';
  }
  final host = uri.host.toLowerCase();
  if (host == '0.0.0.0') {
    return '0.0.0.0 is the address the server listens on, not one you can '
        "connect to. Use the computer's IP address instead.";
  }
  final loopback =
      host == 'localhost' || host.startsWith('127.') || host == '::1';
  final mobile = !isWeb &&
      (platform == TargetPlatform.iOS || platform == TargetPlatform.android);
  if (loopback && mobile) {
    return 'On a phone or tablet, ${uri.host} means the device itself, not '
        "your computer. Enter the computer's Wi-Fi address instead, for "
        'example http://192.168.1.20:5050.';
  }
  if (isWeb && pageScheme == 'https' && uri.scheme == 'http' && !loopback) {
    return 'This page was opened over HTTPS, so the browser blocks a plain '
        'HTTP backend. Open the app over HTTP, or serve the backend over '
        'HTTPS.';
  }
  return null;
}

/// Extra checks to suggest when the address looks right but nothing answers.
String offlineChecklist(
    {required TargetPlatform platform, required bool isWeb}) {
  final mobile = !isWeb &&
      (platform == TargetPlatform.iOS || platform == TargetPlatform.android);
  final buffer = StringBuffer(
      'Check that the backend is running and the address is right.');
  if (mobile) {
    buffer.write(' The phone must be on the same Wi-Fi as the computer, the '
        'backend must run with CERAFLAW_HOST=0.0.0.0, and the computer '
        'firewall must allow it.');
    if (platform == TargetPlatform.iOS) {
      buffer.write(' On iPhone, allow CeraFlaw under Settings > Privacy & '
          'Security > Local Network.');
    }
  }
  return buffer.toString();
}

/// [connectionHint] for the device the app is running on.
String? currentConnectionHint(String baseUrl) => connectionHint(
      baseUrl,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
      pageScheme: kIsWeb ? Uri.base.scheme : 'http',
    );

/// The most useful advice for an unreachable backend on this device.
String currentOfflineAdvice(String baseUrl) =>
    currentConnectionHint(baseUrl) ??
    offlineChecklist(platform: defaultTargetPlatform, isWeb: kIsWeb);
