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
    const navy = Color(0xFF132D3A);
    const teal = Color(0xFF0F7778);
    const canvas = Color(0xFFF2F5F7);

    final scheme = ColorScheme.fromSeed(
      seedColor: teal,
      brightness: Brightness.light,
    ).copyWith(
      primary: teal,
      onPrimary: Colors.white,
      secondary: const Color(0xFFD18B32),
      onSecondary: navy,
      tertiary: const Color(0xFF477EAD),
      surface: Colors.white,
      onSurface: navy,
      error: const Color(0xFFB95048),
      onError: Colors.white,
    );

    return MaterialApp(
      title: 'DABERIA | دابریا — مهندسی نگهداری و دارایی',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: canvas,
        visualDensity: VisualDensity.standard,
        textTheme: Typography.material2021().black.apply(
          bodyColor: navy,
          displayColor: navy,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: canvas,
          foregroundColor: navy,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: navy,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          height: 72,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: const Color(0xFFDCEFED),
          elevation: 5,
          shadowColor: const Color(0x14132D3A),
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: Colors.white,
          indicatorColor: Color(0xFFDCEFED),
          minWidth: 76,
          useIndicator: true,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDE7EA)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDE7EA)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: teal, width: 1.7),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFB95048)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          labelStyle: const TextStyle(
            color: Color(0xFF607984),
            fontWeight: FontWeight.w600,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: teal,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFDCE5E8),
            disabledForegroundColor: const Color(0xFF82949C),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF24515C),
            side: const BorderSide(color: Color(0xFFD6E2E6)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 1,
          shadowColor: const Color(0x10132D3A),
          margin: const EdgeInsets.symmetric(vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE2EAED)),
          ),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: teal,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
          minVerticalPadding: 9,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: Color(0xFFE5ECEF),
          thickness: 1,
          space: 22,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: teal,
          linearTrackColor: Color(0xFFE5EEF0),
          circularTrackColor: Color(0xFFE5EEF0),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF183B48),
          contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: const Color(0xFF183B48),
            borderRadius: BorderRadius.circular(9),
          ),
          textStyle: const TextStyle(color: Colors.white, fontSize: 11),
        ),
      ),
      home: const AppHomePage(),
    );
  }
}
