import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/app_provider.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final provider = AppProvider();
  await provider.init();
  runApp(
    ChangeNotifierProvider.value(
      value: provider,
      child: const MakeApkApp(),
    ),
  );
}

class MakeApkApp extends StatelessWidget {
  const MakeApkApp({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    return MaterialApp(
      title: 'make apk',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) {
        return Directionality(
          textDirection: provider.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        );
      },
      home: provider.isLoggedIn ? const HomeScreen() : const LoginScreen(),
    );
  }
}
