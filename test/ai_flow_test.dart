import 'dart:convert';

import 'package:atwill_list/app.dart';
import 'package:atwill_list/data/event_database.dart';
import 'package:atwill_list/domain/ai.dart';
import 'package:atwill_list/domain/event.dart';
import 'package:atwill_list/services/ai_assistant.dart';
import 'package:atwill_list/services/ai_settings_store.dart';
import 'package:atwill_list/services/image_picker_service.dart';
import 'package:atwill_list/state/event_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

void main() {
  late EventDatabase database;
  late EventController controller;
  late _MemorySettingsStore settingsStore;
  late _FakeAssistant assistant;

  setUp(() async {
    database = EventDatabase.inMemory();
    await database.initialize();
    controller = EventController(database);
    await controller.load();
    settingsStore = _MemorySettingsStore(
      const AiSettings(
        baseUrl: 'https://api.example.com/v1',
        model: 'vision-model',
      ),
    );
    assistant = _FakeAssistant([
      const EventDraft(
        date: '2026-12-25',
        startTime: '09:00',
        endTime: '',
        title: '买牛奶',
      ),
      const EventDraft(
        date: '2026-12-26',
        startTime: '',
        endTime: '',
        title: '整理书桌',
      ),
    ]);
  });

  tearDown(() {
    controller.dispose();
  });

  Widget buildApp({ImagePickerService? imagePicker}) {
    return AtWillApp(
      controller: controller,
      aiSettingsStore: settingsStore,
      aiAssistant: assistant,
      imagePicker: imagePicker ?? const _EmptyImagePicker(),
    );
  }

  testWidgets('AI 结果可统一确认并一次性添加', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('add-event-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-assist-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-assist-button')));
    await tester.pumpAndSettle();
    expect(find.text('文字，图片，Enter换行'), findsOneWidget);
    final inputField = tester.widget<TextField>(
      find.byKey(const ValueKey('ai-input-field')),
    );
    expect(inputField.expands, isTrue);
    expect(inputField.decoration!.filled, isFalse);
    expect(inputField.decoration!.border!.borderSide, BorderSide.none);
    expect(find.byType(Divider), findsNothing);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('ai-send-button')))
          .icon,
      isNotNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey('ai-input-field')),
      '买牛奶，明天整理书桌',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-send-button')));
    await tester.pumpAndSettle();

    expect(find.text('确认整理结果'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-date-field-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-date-field-1')), findsOneWidget);
    expect(find.text('确认添加'), findsOneWidget);
    expect(find.text('确认添加（2）'), findsNothing);
    expect(find.byType(Divider), findsNothing);

    await tester.tap(find.byKey(const ValueKey('ai-confirm-add-button')));
    await tester.pumpAndSettle();

    expect(controller.events, hasLength(2));
    expect(find.text('已添加 2 条事件'), findsOneWidget);
    expect(find.text('买牛奶'), findsOneWidget);
    expect(find.text('整理书桌'), findsOneWidget);
  });

  testWidgets('直接关闭 AI 对话框后清空文字和图片', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ai-assist-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ai-input-field')),
      '关闭后不应保留',
    );
    await tester.tap(find.byKey(const ValueKey('ai-close-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ai-input-field')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('ai-assist-button')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('ai-input-field')),
    );
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('Ctrl+Enter 可发送，删除结果后只添加剩余事件', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ai-assist-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-input-field')));
    await tester.enterText(
      find.byKey(const ValueKey('ai-input-field')),
      '整理两条事件',
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('确认整理结果'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai-remove-event-button-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-confirm-add-button')));
    await tester.pumpAndSettle();

    expect(controller.events, hasLength(1));
    expect(controller.events.single.title, '整理书桌');
  });

  testWidgets('多次添加同一张图片时只保留一份', (tester) async {
    const picker = _RepeatingImagePicker();
    await tester.pumpWidget(buildApp(imagePicker: picker));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ai-assist-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-add-image-button')));
    await tester.pumpAndSettle();
    expect(find.text('1/4'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-add-image-button')));
    await tester.pumpAndSettle();
    expect(find.text('1/4'), findsOneWidget);
    expect(find.textContaining('重复，已忽略'), findsOneWidget);
  });

  testWidgets('未配置时引导进入设置并在保存后返回主页', (tester) async {
    settingsStore = _MemorySettingsStore(null);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ai-assist-button')));
    await tester.pumpAndSettle();
    expect(find.text('请先完成 AI 设置'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-open-settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('AI 设置'), findsOneWidget);
    expect(find.text('model(VLM)'), findsOneWidget);
    expect(find.text('api key'), findsOneWidget);
    expect(find.text('api key（可选）'), findsNothing);
    expect(find.text('显示'), findsNothing);
    expect(find.text('隐藏'), findsNothing);
    final apiKeyInputFinder = find.descendant(
      of: find.byKey(const ValueKey('ai-api-key-field')),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(apiKeyInputFinder).keyboardType,
      TextInputType.text,
    );
    expect(tester.widget<TextField>(apiKeyInputFinder).obscureText, isFalse);
    expect(find.byKey(const ValueKey('ai-api-key-mask')), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('ai-api-key-visibility-button')),
    );
    await tester.pump();
    expect(tester.widget<TextField>(apiKeyInputFinder).obscureText, isFalse);
    expect(find.byKey(const ValueKey('ai-api-key-mask')), findsNothing);
    expect(find.textContaining('公网 base url 必须使用 HTTPS'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('ai-base-url-field')),
      'https://api.example.com/v1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('ai-model-field')),
      'vision-model',
    );
    await tester.tap(find.byKey(const ValueKey('ai-settings-save-button')));
    await tester.pumpAndSettle();

    expect(find.text('AtWill'), findsOneWidget);
    expect(settingsStore.settings?.baseUrl, 'https://api.example.com/v1');
  });
}

class _MemorySettingsStore implements AiSettingsStore {
  _MemorySettingsStore(this.settings);

  AiSettings? settings;

  @override
  Future<AiSettings?> load() async => settings;

  @override
  Future<void> save(AiSettings settings) async {
    this.settings = settings;
  }
}

class _FakeAssistant implements AiAssistant {
  _FakeAssistant(this.events);

  final List<EventDraft> events;

  @override
  Future<List<EventDraft>> extract({
    required AiSettings settings,
    required String text,
    required List<AiInputImage> images,
    required DateTime now,
    AiRequestCancellation? cancellation,
  }) async {
    return events;
  }
}

class _EmptyImagePicker implements ImagePickerService {
  const _EmptyImagePicker();

  @override
  Future<ImagePickResult> pickImages({required int maxCount}) async {
    return const ImagePickResult(images: []);
  }
}

class _RepeatingImagePicker implements ImagePickerService {
  const _RepeatingImagePicker();

  static final AiInputImage _image = AiInputImage(
    name: 'dot.png',
    mimeType: 'image/png',
    bytes: base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
      '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    ),
  );

  @override
  Future<ImagePickResult> pickImages({required int maxCount}) async {
    return ImagePickResult(images: [_image]);
  }
}
