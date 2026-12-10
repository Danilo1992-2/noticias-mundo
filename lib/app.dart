import 'package:material_ui/material_ui.dart';

import 'di.dart';
import 'presentation/app/app_presenter.dart';
import 'presentation/home/home_page.dart';
import 'services/webview_link_resolver.dart';

class MundoNewsApp extends StatefulWidget {
  const MundoNewsApp({super.key, required this.deps});
  final AppDependencies deps;

  @override
  State<MundoNewsApp> createState() => _MundoNewsAppState();
}

class _MundoNewsAppState extends State<MundoNewsApp> implements AppView {
  ThemeMode _mode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    widget.deps.appPresenter.attach(this);
  }

  @override
  void dispose() {
    widget.deps.appPresenter.detach();
    super.dispose();
  }

  @override
  void applyTheme(ThemeChoice choice) {
    if (!mounted) return;
    setState(() {
      _mode = switch (choice) {
        ThemeChoice.system => ThemeMode.system,
        ThemeChoice.light => ThemeMode.light,
        ThemeChoice.dark => ThemeMode.dark,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return DependenciesScope(
      deps: widget.deps,
      child: MaterialApp(
        title: 'MundoNews',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: _mode,
        builder: (context, child) => LinkResolverHost(resolver: widget.deps.linkResolver, child: child!),
        home: const HomePage(),
      ),
    );
  }
}

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0B6E99), brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 1,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
  );
}
