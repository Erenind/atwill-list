import 'package:material_ui/material_ui.dart';

import 'state/event_controller.dart';
import 'theme/app_theme.dart';
import 'ui/home_page.dart';

class AtWillApp extends StatelessWidget {
  const AtWillApp({super.key, required this.controller});

  final EventController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AtWill',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: HomePage(controller: controller),
    );
  }
}
