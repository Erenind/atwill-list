import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/event_database.dart';
import 'services/ai_assistant.dart';
import 'services/ai_settings_store.dart';
import 'services/image_picker_service.dart';
import 'state/event_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final supportDirectory = await getApplicationSupportDirectory();
  final database = EventDatabase.open(
    '${supportDirectory.path}/atwill_list.sqlite',
  );
  await database.initialize();

  final controller = EventController(database);
  await controller.load();

  runApp(
    AtWillApp(
      controller: controller,
      aiSettingsStore: FileAiSettingsStore(supportDirectory.path),
      aiAssistant: const OpenAiCompatibleAssistant(),
      imagePicker: const MethodChannelImagePicker(),
    ),
  );
}
