import 'package:integration_test/integration_test.dart';

import '../test/flows/app_flow.dart';

/// Mesmo fluxo de `test/app_flow_test.dart`, rodando num aparelho ou emulador:
///
/// ```
/// flutter test integration_test --dart-define=API_URL=http://10.0.2.2:5000/v0
/// ```
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  appFlowTests();
}
