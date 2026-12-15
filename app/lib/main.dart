import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/environment.dart';
import 'package:saca/providers.dart';

import 'package:saca/navigations/tab.navigation.dart';
import 'package:saca/views/splashscreen.view.dart';

Future main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Environment.ensureConfigured();

  runApp(
    ProviderScope(child: MyApp()),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'SACA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.purple,
        colorScheme: ColorScheme.fromSwatch().copyWith(primary: Colors.purple, secondary: Colors.yellow).copyWith(error: Colors.red),
        fontFamily: 'Quicksand',
        appBarTheme: AppBarTheme(
          toolbarTextStyle: TextStyle(fontFamily: 'OpenSans', fontSize: 20),
          titleTextStyle: TextStyle(fontFamily: 'OpenSans', fontSize: 20),
        ),
      ),
      home: FutureBuilder(
        future: ref.read(sessionProvider.notifier).tryAutoLoginAsync(),
        builder: (ctx, snp) => snp.connectionState == ConnectionState.done ? TabsScreen() : SplashScreen(),
      ),
      // initialRoute: '/',
      routes: {
        // '/': (ctx) => TabsScreen(),
        // CreateImage.routeName: (ctx) => CreateImage(),
      },
      onGenerateRoute: (settings) {
        // print(settings.arguments);
        return MaterialPageRoute(
          builder: (ctx) => TabsScreen(),
        );
      },
      onUnknownRoute: (settings) => MaterialPageRoute(
        builder: (ctx) => TabsScreen(),
      ),
    );
  }
}
