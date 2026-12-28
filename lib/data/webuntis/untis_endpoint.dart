import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where WebUntis requests are sent.
///
/// This lives next to the HTTP client rather than in `core/app_state.dart`
/// because it is part of the request layer: every repository builds its URLs
/// through [untisBaseUrl], so the development-server override has to be
/// reachable from below the UI.

/// Default address of a locally running UntisPlus development server.
const String kDefaultDevServerUrl = 'localhost:3000';

/// Defaults matching the development server's seed contract.
const String kDefaultDevServerSchoolName = 'demo';
const String kDefaultDevServerUsername = 'testuser';
const String kDefaultDevServerPassword = 'testpass';
const int kDefaultDevServerPersonId = 123;
const int kDefaultDevServerPersonType = 5;

/// Source of the development server itself, linked from the developer-mode
/// settings so it can be cloned and started. The README there is the
/// authoritative setup guide; the app only points at the repository.
const String kDevServerRepositoryUrl =
    'https://github.com/OseMine/UntisPlus-dev-server';

/// How the dev-mode status is communicated to the user.
enum DevModeNotificationStyle {
  /// Show a popup dialog on app start when dev server is detected.
  popup,

  /// Show a persistent green bar at the top of the app.
  bar,

  /// No visual indicator.
  none,
}

/// Developer mode redirects WebUntis requests to a local development
/// server instead of the active account's school, so backend work can be
/// exercised without a real school backend.
///
/// It is mutually exclusive with demo mode: demo mode answers from local
/// sample data and performs no requests at all.
/// Dev mode CAN run alongside a real school account — the dev server simply
/// takes precedence when reachable.
final ValueNotifier<bool> devModeNotifier = ValueNotifier(false);

/// Host (and optional port) of the development server, without a scheme.
final ValueNotifier<String> devServerUrlNotifier = ValueNotifier(
  kDefaultDevServerUrl,
);

/// Whether development-server requests use `https://` instead of `http://`.
/// School servers are always reached over HTTPS. The development server only
/// speaks HTTPS, so this defaults to `true`.
final ValueNotifier<bool> devUseHttpsNotifier = ValueNotifier(true);

/// School name for the development server (used for authentication, like a
/// real school login).
final ValueNotifier<String> devServerSchoolNameNotifier = ValueNotifier(
  kDefaultDevServerSchoolName,
);

/// Username for the development server authentication.
final ValueNotifier<String> devServerUsernameNotifier = ValueNotifier(
  kDefaultDevServerUsername,
);

/// Password for the development server authentication.
final ValueNotifier<String> devServerPasswordNotifier = ValueNotifier(
  kDefaultDevServerPassword,
);

/// How to notify the user that dev mode is active and using the dev server.
final ValueNotifier<DevModeNotificationStyle> devModeNotificationStyleNotifier =
    ValueNotifier(DevModeNotificationStyle.popup);

/// Whether the dev server was successfully detected and is being used.
/// Updated on app start by [checkDevServerReachable].
final ValueNotifier<bool> devServerReachableNotifier = ValueNotifier(false);

/// Strips any scheme, path, query or fragment that was pasted into the address
/// field, leaving the bare `host[:port]` the WebUntis client expects.
String normalizeDevServerUrl(String value) {
  var host = value.trim();
  if (host.isEmpty) return kDefaultDevServerUrl;
  host = host.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '');
  host = host.split('/').first.split('?').first.split('#').first;
  return host.isEmpty ? kDefaultDevServerUrl : host;
}

/// Loads the persisted developer-mode preferences. Background isolates and
/// the app entry point both call this before any WebUntis request.
void loadDevModePreferences(SharedPreferences prefs) {
  devModeNotifier.value = prefs.getBool('devMode') ?? false;
  devServerUrlNotifier.value = normalizeDevServerUrl(
    prefs.getString('devServerUrl') ?? kDefaultDevServerUrl,
  );
  devUseHttpsNotifier.value = prefs.getBool('devUseHttps') ?? true;
  devServerSchoolNameNotifier.value =
      prefs.getString('devServerSchoolName') ?? kDefaultDevServerSchoolName;
  devServerUsernameNotifier.value =
      prefs.getString('devServerUsername') ?? kDefaultDevServerUsername;
  devServerPasswordNotifier.value =
      prefs.getString('devServerPassword') ?? kDefaultDevServerPassword;
  final style = prefs.getString('devModeNotificationStyle');
  devModeNotificationStyleNotifier.value = DevModeNotificationStyle.values
      .firstWhere(
        (value) => value.name == style,
        orElse: () => DevModeNotificationStyle.popup,
      );
}

String effectiveDevSchoolName() {
  final value = devServerSchoolNameNotifier.value.trim();
  return value.isEmpty ? kDefaultDevServerSchoolName : value;
}

/// School name sent to WebUntis. Developer mode always uses the development
/// server's configured school; normal mode keeps the account's school.
String effectiveWebUntisSchoolName(String schoolName) =>
    shouldUseDevServer() ? effectiveDevSchoolName() : schoolName;

String effectiveDevUsername() {
  final value = devServerUsernameNotifier.value.trim();
  return value.isEmpty ? kDefaultDevServerUsername : value;
}

String effectiveDevPassword() {
  final value = devServerPasswordNotifier.value;
  return value.isEmpty ? kDefaultDevServerPassword : value;
}

int effectiveWebUntisPersonId(int personId) =>
    shouldUseDevServer() ? kDefaultDevServerPersonId : personId;

int effectiveWebUntisPersonType(int personType) =>
    shouldUseDevServer() ? kDefaultDevServerPersonType : personType;

/// Base URL of the configured development server, or `null` when developer
/// mode is off.
String? _devServerBaseUrl() {
  if (!devModeNotifier.value) return null;
  final scheme = devUseHttpsNotifier.value ? 'https' : 'http';
  return '$scheme://${normalizeDevServerUrl(devServerUrlNotifier.value)}';
}

/// HTTP client for WebUntis traffic. Developer mode disables TLS certificate
/// verification because the local development server uses a self-signed
/// certificate. Turning developer mode off restores normal verification.
http.Client createWebUntisHttpClient() {
  final client = HttpClient()
    ..badCertificateCallback = (certificate, host, port) =>
        devModeNotifier.value;
  return IOClient(client);
}

/// Base URL a WebUntis request for [schoolUrl] is sent to.
///
/// A school server is always reached over HTTPS. Developer mode is the single
/// exception: it targets the configured local server and honours the explicit
/// HTTP/HTTPS choice, regardless of whether that server currently answers.
String untisBaseUrl({required String schoolUrl}) {
  return shouldUseDevServer()
      ? _devServerBaseUrl()!
      : 'https://${schoolUrl.trim()}';
}

/// Base URL of the public WebUntis school directory.
///
/// The directory is a shared service rather than a per-school backend, but it
/// is still part of the onboarding flow, so developer mode redirects it to the
/// local server and lets backend work be exercised without querying the real
/// Untis infrastructure. Callers keep the same request and response shape.
String untisDirectoryBaseUrl() =>
    shouldUseDevServer() ? _devServerBaseUrl()! : 'https://mobile.webuntis.com';

/// Checks if the configured dev server is reachable by making a lightweight
/// request. Updates [devServerReachableNotifier] with the result.
///
/// Returns `true` if the server responded successfully, `false` otherwise.
/// This is called on app start when dev mode is enabled.
Future<bool> checkDevServerReachable() async {
  if (!devModeNotifier.value) {
    devServerReachableNotifier.value = false;
    return false;
  }
  final baseUrl = _devServerBaseUrl();
  if (baseUrl == null) {
    devServerReachableNotifier.value = false;
    return false;
  }
  try {
    // Try a lightweight endpoint that the dev server should expose.
    // Using a short timeout so startup isn't blocked.
    final client = createWebUntisHttpClient();
    try {
      final response = await client
          .get(
            Uri.parse('$baseUrl/healthz'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 3));
      final reachable = response.statusCode == 200;
      devServerReachableNotifier.value = reachable;
      return reachable;
    } finally {
      client.close();
    }
  } catch (_) {
    devServerReachableNotifier.value = false;
    return false;
  }
}

/// Whether the dev server should be used for requests. Whenever developer mode
/// is enabled, all WebUntis requests go to the dev server instead of a school.
bool shouldUseDevServer() => devModeNotifier.value;
