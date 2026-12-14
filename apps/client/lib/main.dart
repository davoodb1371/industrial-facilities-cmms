import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'src/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IndustrialFacilitiesApp());
}

class IndustrialFacilitiesApp extends StatelessWidget {
  const IndustrialFacilitiesApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seedColor = Color(0xFF176B67);

    return MaterialApp(
      title: 'مدیریت نگهداری تأسیسات',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa'),
      supportedLocales: const [
        Locale('fa'),
        Locale('en'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seedColor),
        useMaterial3: true,
      ),
      home: const AppHomePage(),
    );
  }
}
