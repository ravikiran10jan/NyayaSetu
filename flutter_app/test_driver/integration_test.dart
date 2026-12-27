import 'package:integration_test/integration_test_driver.dart';

// `flutter drive` needs this extended driver. It is also why the gate uses
// the driver rather than the bare `flutter test integration_test` command:
// the driver protocol has no fixed loader timeout, whereas the plain command
// kills a slow cold simulator build and reports it as a spurious failure.
Future<void> main() => integrationDriver();
