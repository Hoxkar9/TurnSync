import 'core/lab.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'core/roster.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/organization.dart';
import 'core/theme.dart';
import 'data/demo.dart';
import 'features/access.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Roster.instance.load();
  if (!offlineLab &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp();
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
  }
  runApp(const TurnSync());
}

class TurnSync extends StatefulWidget {
  const TurnSync({super.key, this.directory = const DemoDirectory()});
  final Directory directory;

  @override
  State<TurnSync> createState() => _TurnSyncState();
}

class _TurnSyncState extends State<TurnSync> {
  Locale locale = const Locale('es');

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TurnSync',
    debugShowCheckedModeBanner: false,
    theme: companyTheme(),
    locale: locale,
    supportedLocales: const [Locale('es'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Access(
      directory: widget.directory,
      changeLanguage: (value) => setState(() => locale = value),
    ),
  );
}
