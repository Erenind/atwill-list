import 'package:material_ui/material_ui.dart';

import 'services/ai_assistant.dart';
import 'services/ai_settings_store.dart';
import 'services/image_picker_service.dart';
import 'state/event_controller.dart';
import 'theme/app_theme.dart';
import 'ui/home_page.dart';

class AtWillApp extends StatelessWidget {
  const AtWillApp({
    super.key,
    required this.controller,
    this.aiSettingsStore,
    this.aiAssistant,
    this.imagePicker,
  });

  final EventController controller;
  final AiSettingsStore? aiSettingsStore;
  final AiAssistant? aiAssistant;
  final ImagePickerService? imagePicker;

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
      home: HomePage(
        controller: controller,
        aiSettingsStore: aiSettingsStore,
        aiAssistant: aiAssistant,
        imagePicker: imagePicker,
      ),
    );
  }
}
