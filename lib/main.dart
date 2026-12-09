import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'data/database.dart';
import 'data/repository.dart';
import 'l10n/strings.dart';
import 'services/reminders.dart';
import 'state/app_state.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  await initializeDateFormatting('en_US');
  Intl.defaultLocale = S.dateLocale;
  final db = await openMintoDb();
  final reminders = Reminders();
  try {
    await reminders.init();
  } catch (e) {
    debugPrint('Could not start reminders: $e');
  }
  final state = AppState(Repo(db), reminders: reminders);
  await state.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const MintoApp()));
}

class MintoApp extends StatelessWidget {
  const MintoApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild everything when the language changes.
    final code = context.select<AppState, String>((s) => S.code);
    return MaterialApp(
      title: 'Minto',
      debugShowCheckedModeBanner: false,
      locale: Locale(code),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildMintoTheme(),
      themeMode: ThemeMode.dark,
      home: const HomeShell(),
    );
  }
}
