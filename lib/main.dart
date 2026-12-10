import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'di.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final deps = await AppDependencies.create();
  runApp(MundoNewsApp(deps: deps));
}
