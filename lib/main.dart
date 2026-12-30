import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_state.dart';
import 'github.dart';
import 'monitor.dart';
import 'ui/about.dart';
import 'ui/project.dart';
import 'ui/projects.dart';
import 'ui/run.dart';
import 'ui/signin.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  app.addListener(monitor.sync);
  app.init();
  runApp(const BuildApp());
}

ThemeData _theme(Color seed, Brightness brightness) {
  final light = brightness == Brightness.light;
  var scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity);
  if (light) scheme = scheme.copyWith(primary: seed, onPrimary: Colors.white);
  // برجاندي للأيقونات، ودرجة أفتح في الوضع الليلي عشان تبان.
  final accent = light ? seed : const Color(0xFFFF8FA3);
  final surfaceTint = light ? const Color(0xFFFFF1F3) : const Color(0xFF2A171B);
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Tajawal');
  return base.copyWith(
    scaffoldBackgroundColor: light ? const Color(0xFFFCF8F8) : scheme.surface,
    iconTheme: IconThemeData(color: accent),
    popupMenuTheme: PopupMenuThemeData(color: surfaceTint, shape: round),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surfaceTint),
    dialogTheme: DialogThemeData(backgroundColor: surfaceTint, shape: round),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: seed,
      foregroundColor: Colors.white,
      shape: round,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent, borderRadius: BorderRadius.circular(8)),
    appBarTheme: AppBarTheme(
      centerTitle: true,
      iconTheme: IconThemeData(color: accent),
      actionsIconTheme: IconThemeData(color: accent),
      elevation: 0,
      scrolledUnderElevation: 0.5,
      backgroundColor: brightness == Brightness.light ? Colors.white : scheme.surface,
      foregroundColor: scheme.onSurface,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontFamily: 'Tajawal',
        fontWeight: FontWeight.w800,
        fontSize: 20,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: surfaceTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: accent.withValues(alpha: 0.18)),
      ),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: brightness == Brightness.light ? Colors.white : scheme.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: accent,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,fontFamily: 'Tajawal', fontWeight: FontWeight.w600, fontSize: 15),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.5)),
    tabBarTheme: TabBarThemeData(
      labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800, fontSize: 14),
      unselectedLabelStyle:
          const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w600, fontSize: 14),
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      dividerColor: scheme.outlineVariant.withValues(alpha: 0.6),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: brightness == Brightness.light ? Colors.white : scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700, fontSize: 12),
      ),
    ),
  );
}

class BuildApp extends StatelessWidget {
  const BuildApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF800020);
    return MaterialApp(
      title: 'Build App',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _theme(seed, Brightness.light),
      darkTheme: _theme(seed, Brightness.dark),
      themeMode: ThemeMode.system,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const _Gate(),
    );
  }
}

class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  bool _routed = false;

  @override
  void initState() {
    super.initState();
    app.addListener(_maybeRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeRoute());
  }

  @override
  void dispose() {
    app.removeListener(_maybeRoute);
    super.dispose();
  }

  /// Demo/preview builds only: ?screen=project|run|about opens that screen.
  void _maybeRoute() {
    if (_routed || !AppState.demoMode) return;
    final screen = Uri.base.queryParameters['screen'];
    if (screen == null || screen.isEmpty) return;
    if (!app.signedIn || !mounted) return;
    _routed = true;
    final api = app.api!;
    Widget? target;
    switch (screen) {
      case 'about':
        target = const AboutScreen();
        break;
      case 'project':
      case 'files':
      case 'builds':
      case 'run':
        final repo = Repo(
          owner: 'hamadacapoo1',
          name: 'al-hasba-calculator',
          fullName: 'hamadacapoo1/al-hasba-calculator',
          private: true,
          defaultBranch: 'main',
          updatedAt: '2026-12-22T18:10:00Z',
          description: 'آلة حاسبة عربية',
          language: 'Dart',
        );
        target = screen == 'run'
            ? RunScreen(repo: repo, runId: 901)
            : ProjectScreen(repo: repo);
        break;
    }
    if (target == null) return;
    api.hashCode; // keep analyzer quiet about unused local
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => target!));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        if (app.booting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return app.signedIn ? const ProjectsScreen() : const SignInScreen();
      },
    );
  }
}
