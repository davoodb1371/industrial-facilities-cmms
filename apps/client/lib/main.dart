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
    const ink = Color(0xFFE7EFF3);
    const teal = Color(0xFF36B7AE);
    const canvas = Color(0xFF0B141B);
    const panel = Color(0xFF152630);
    const panelRaised = Color(0xFF1D303A);
    const outline = Color(0xFF344B56);

    final scheme = ColorScheme.fromSeed(
      seedColor: teal,
      brightness: Brightness.dark,
    ).copyWith(
      primary: teal,
      onPrimary: const Color(0xFF071519),
      secondary: const Color(0xFFE6A34A),
      onSecondary: const Color(0xFF21190D),
      tertiary: const Color(0xFF80AFCF),
      surface: panel,
      onSurface: ink,
      error: const Color(0xFFF07870),
      onError: const Color(0xFF241312),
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
        textTheme: Typography.material2021().black.apply(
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
        navigationBarTheme: const NavigationBarThemeData(
          height: 64,
          backgroundColor: panel,
          surfaceTintColor: Colors.transparent,
          indicatorColor: Color(0xFF24524F),
          elevation: 0,
          shadowColor: Colors.transparent,
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(color: Color(0xFFC6D4DA), fontWeight: FontWeight.w600),
          ),
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: panel,
          indicatorColor: Color(0xFF24524F),
          minWidth: 82,
          useIndicator: true,
          selectedIconTheme: IconThemeData(color: teal),
          unselectedIconTheme: IconThemeData(color: Color(0xFF9FB2BB)),
          selectedLabelTextStyle: TextStyle(color: ink, fontWeight: FontWeight.w700),
          unselectedLabelTextStyle: TextStyle(color: Color(0xFF9FB2BB)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: panelRaised,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: outline),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: outline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: teal, width: 1.6),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: Color(0xFFF07870)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          labelStyle: const TextStyle(
            color: Color(0xFFA8BBC3),
            fontWeight: FontWeight.w600,
          ),
          hintStyle: const TextStyle(color: Color(0xFF8197A1)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: teal,
            foregroundColor: const Color(0xFF071519),
            disabledBackgroundColor: const Color(0xFF293C45),
            disabledForegroundColor: const Color(0xFF81939A),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFC6E6E2),
            side: const BorderSide(color: outline),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        cardTheme: CardThemeData(
          color: panel,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shadowColor: Colors.transparent,
          margin: const EdgeInsets.symmetric(vertical: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: outline),
          ),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: teal,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
          minVerticalPadding: 9,
          textColor: ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: Color(0xFF2B414C),
          thickness: 1,
          space: 22,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: teal,
          linearTrackColor: Color(0xFF2A3D47),
          circularTrackColor: Color(0xFF2A3D47),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF203B45),
          contentTextStyle: const TextStyle(color: ink, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: const Color(0xFF203B45),
            borderRadius: BorderRadius.circular(9),
          ),
          textStyle: const TextStyle(color: ink, fontSize: 11),
        ),
      ),
      home: const AppHomePage(),
    );
  }
}
