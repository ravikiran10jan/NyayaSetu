import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Driver for capturing App Store screenshots at device resolution.
///
/// `integration_test` takes the screenshots inside the app and hands the bytes
/// back over the driver channel, so this driver is what writes them to disk.
/// Plain `integrationDriver()` discards them.
Future<void> main() async {
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final Directory dir = Directory('screenshots');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final File file = File('${dir.path}/$name.png');
      await file.writeAsBytes(bytes, flush: true);
      // ignore: avoid_print
      print('SHOT saved ${file.path} (${bytes.length} bytes)');
      return true;
    },
  );
}
