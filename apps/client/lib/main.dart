import 'package:material_ui/material_ui.dart';

import 'src/executive_command_page.dart';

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
    const seedColor = Color(0xFF0F7778);

    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
    ).copyWith(
      primary: teal,
      secondary: const Color(0xFFD18B32),
      surface: const Color(0xFFF4F6F8),
      onSurface: navy,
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
        scaffoldBackgroundColor: const Color(0xFFF4F6F8),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF4F6F8),
          foregroundColor: navy,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE1E9ED)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE1E9ED)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: teal, width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: .65,
          margin: const EdgeInsets.symmetric(vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
            side: const BorderSide(color: Color(0xFFE5ECF0)),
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
          color: Color(0xFFE7EDF0),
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
      ),
      home: const ExecutiveCommandPage(),
    );
  }
}
