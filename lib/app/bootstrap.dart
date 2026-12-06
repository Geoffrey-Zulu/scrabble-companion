import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorLogging();

  runApp(const ProviderScope(child: ScrabbleApp()));
}

/// Logs uncaught errors to the console (logcat in release) instead of letting
/// them vanish. There is no crash-reporting service; this keeps failures
/// visible while debugging and in bug reports.
@visibleForTesting
void installErrorLogging() {
  FlutterError.onError = FlutterError.presentError;
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    debugPrint('Uncaught error: $error\n$stackTrace');
    return true;
  };
}
