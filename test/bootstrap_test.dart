import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/app/bootstrap.dart';

void main() {
  test('uncaught errors are logged instead of dropped', () {
    final previousFlutterHandler = FlutterError.onError;
    final previousPlatformHandler = PlatformDispatcher.instance.onError;
    final previousPrint = debugPrint;
    final logged = <String?>[];
    debugPrint = (message, {wrapWidth}) => logged.add(message);
    addTearDown(() {
      FlutterError.onError = previousFlutterHandler;
      PlatformDispatcher.instance.onError = previousPlatformHandler;
      debugPrint = previousPrint;
    });

    installErrorLogging();

    expect(FlutterError.onError, FlutterError.presentError);
    final handled = PlatformDispatcher.instance.onError!(
      StateError('boom'),
      StackTrace.empty,
    );
    expect(handled, isTrue);
    expect(logged.single, contains('boom'));
  });
}
