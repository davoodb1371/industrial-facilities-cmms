import 'package:material_ui/material_ui.dart';

import 'src/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IndustrialFacilitiesApp());
}

class IndustrialFacilitiesApp extends StatelessWidget {
  const IndustrialFacilitiesApp({super.key});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFF2F5FB);
    const muted = Color(0xFFABB8CB);
    const primary = Color(0xFF6F91FF);
    const mint = Color(0xFF4AD6C8);
    const canvas = Color(0xFF111722);
    const panel = Color(0xFF1B2533);
    const panelRaised = Color(0xFF29364A);
    const outline = Color(0xFF3D4B62);

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: primary,
      onPrimary: const Color(0xFF111722),
      primaryContainer: const Color(0xFF344A7D),
      onPrimaryContainer: const Color(0xFFE1E8FF),
      secondary: mint,
      onSecondary: const Color(0xFF092B2B),
      secondaryContainer: const Color(0xFF1E494B),
      onSecondaryContainer: const Color(0xFFD8FFF7),
      tertiary: const Color(0xFFB1A0FF),
      onTertiary: const Color(0xFF211A3A),
      surface: panel,
      onSurface: ink,
      surfaceContainerLowest: canvas,
      surfaceContainerLow: const Color(0xFF17202D),
      surfaceContainer: panel,
      surfaceContainerHigh: panelRaised,
      surfaceContainerHighest: const Color(0xFF334158),
      outline: outline,
      outlineVariant: const Color(0xFF303D52),
      error: const Color(0xFFFF7485),
      onError: const Color(0xFF2A1118),
    );

    return MaterialApp(
      title: 'DABERIA | دابریا — مهندسی نگهداری و دارایی',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: canvas,
        visualDensity: VisualDensity.standard,
        textTheme: Typography.material2021().white.apply(
          bodyColor: ink,
          displayColor: ink,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: panel,
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: ink,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 68,
          backgroundColor: panel,
          surfaceTintColor: Colors.transparent,
          indicatorColor: const Color(0xFF344A7D),
          indicatorShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
          shadowColor: Colors.transparent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.selected) ? ink : muted,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: panel,
          indicatorColor: Color(0xFF344A7D),
          minWidth: 82,
          useIndicator: true,
          selectedIconTheme: IconThemeData(color: primary),
          unselectedIconTheme: IconThemeData(color: muted),
          selectedLabelTextStyle: TextStyle(color: ink, fontWeight: FontWeight.w800),
          unselectedLabelTextStyle: TextStyle(color: muted),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: panelRaised,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: outline),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: outline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: primary, width: 1.8),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: Color(0xFFFF7485)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          labelStyle: const TextStyle(color: muted, fontWeight: FontWeight.w600),
          hintStyle: const TextStyle(color: Color(0xFF8493AB)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: const Color(0xFF101626),
            disabledBackgroundColor: const Color(0xFF303D52),
            disabledForegroundColor: const Color(0xFF8493AB),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFDCE5FF),
            side: const BorderSide(color: outline),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        cardTheme: CardThemeData(
          color: panel,
          surfaceTintColor: Colors.transparent,
          elevation: 1,
          shadowColor: const Color(0x44000000),
          margin: const EdgeInsets.symmetric(vertical: 5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: outline),
          ),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: primary,
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
          minVerticalPadding: 10,
          textColor: ink,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        dividerTheme: const DividerThemeData(
          color: Color(0xFF303D52),
          thickness: 1,
          space: 22,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: primary,
          linearTrackColor: Color(0xFF303D52),
          circularTrackColor: Color(0xFF303D52),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF29364A),
          contentTextStyle: const TextStyle(color: ink, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: outline),
          ),
        ),
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: const Color(0xFF29364A),
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(color: ink, fontSize: 11),
        ),
      ),
      home: const AppHomePage(),
    );
  }
}
