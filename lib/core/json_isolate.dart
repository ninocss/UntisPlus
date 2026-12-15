import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show WidgetsBinding;

/// Minimum payload length (UTF-16 code units) before offloading JSON decoding
/// to a background isolate.
const int kJsonIsolateThresholdBytes = 24 * 1024;

bool _canUseBackgroundIsolate() {
  if (kIsWeb) return false;
  // Never spawn real OS isolates under `flutter test`: FakeAsync in
  // testWidgets hangs waiting on background isolate ReceivePorts.
  if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
  try {
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    if (bindingName.contains('TestWidgetsFlutterBinding')) return false;
  } catch (_) {
    // Binding not initialized yet — safe to run isolate.
  }
  return true;
}

/// Decodes [source] on a background isolate when its size exceeds
/// [kJsonIsolateThresholdBytes] outside of web and `flutter_test`.
Future<dynamic> decodeJsonOffMain(String source) {
  if (source.length < kJsonIsolateThresholdBytes || !_canUseBackgroundIsolate()) {
    return Future<dynamic>.value(jsonDecode(source));
  }
  return Isolate.run(() => jsonDecode(source));
}

/// Encodes [value] to JSON, optionally offloading larger payloads (such as
/// timetable snapshots) to a background isolate outside of web and `flutter_test`.
Future<String> encodeJsonOffMain(
  Object? value, {
  bool preferIsolate = false,
}) async {
  if (!preferIsolate || !_canUseBackgroundIsolate()) {
    return jsonEncode(value);
  }
  try {
    return await Isolate.run(() => jsonEncode(value));
  } on ArgumentError {
    // Fallback if a caller passed an object containing closures or non-sendables.
    return jsonEncode(value);
  }
}
