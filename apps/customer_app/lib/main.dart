import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import 'cart.dart';
import 'screens/home_shell.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.initSupabase();
  runApp(const CustomerApp());
}

class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => Cart()),
        ChangeNotifierProvider(create: (_) => StoreState()..load()),
      ],
      child: MaterialApp(
        title: AppConfig.storeName,
        debugShowCheckedModeBanner: false,
        theme: satTheme(),
        home: const HomeShell(),
      ),
    );
  }
}
