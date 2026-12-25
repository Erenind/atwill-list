import 'dart:convert';
import 'dart:io';

import 'package:atwill_list/domain/ai.dart';
import 'package:atwill_list/services/ai_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AI 设置校验', () {
    test('允许 HTTPS 和本机或局域网 HTTP，拒绝公网 HTTP', () {
      expect(
        AiSettingsValidator.validateBaseUrl('https://api.example.com/v1'),
        isNull,
      );
      expect(
        AiSettingsValidator.validateBaseUrl('http://127.0.0.1:11434/v1'),
        isNull,
      );
      expect(
        AiSettingsValidator.validateBaseUrl('http://192.168.1.8:8000/v1'),
        isNull,
      );
      expect(
        AiSettingsValidator.validateBaseUrl('http://api.example.com/v1'),
        '公网地址必须使用 HTTPS',
      );
    });

    test('拼接接口地址时规范化末尾斜杠和完整路径', () {
      expect(
        AiSettingsValidator.chatCompletionsUri('https://api.example.com/v1/')
            .toString(),
        'https://api.example.com/v1/chat/completions',
      );
      expect(
        AiSettingsValidator.chatCompletionsUri(
          'https://api.example.com/v1/chat/completions/',
        ).toString(),
        'https://api.example.com/v1/chat/completions',
      );
    });
  });

  group('AI 私有配置存储', () {
    late Directory directory;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp(
        'atwill-list-ai-settings.',
      );
    });

    tearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });

    test('保存后可在新的存储实例中读取', () async {
      final store = FileAiSettingsStore(directory.path);
      const settings = AiSettings(
        baseUrl: 'https://api.example.com/v1',
        model: 'vision-model',
        apiKey: 'test-key',
      );

      await store.save(settings);
      final loaded = await FileAiSettingsStore(directory.path).load();

      expect(loaded, isNotNull);
      expect(loaded!.baseUrl, settings.baseUrl);
      expect(loaded.model, settings.model);
      expect(loaded.apiKey, settings.apiKey);

      const updated = AiSettings(
        baseUrl: 'https://api.example.com/v1',
        model: 'vision-model-v2',
        apiKey: '',
      );
      await store.save(updated);
      final reloaded = await store.load();
      expect(reloaded?.model, 'vision-model-v2');
      expect(reloaded?.apiKey, isEmpty);

      if (Platform.isLinux) {
        final file = File('${directory.path}/ai_settings.json');
        final permissions = (await file.stat()).mode & 0x1ff;
        expect(permissions, 0x180, reason: '配置文件权限应为 0600');
      }
    });

    test('配置文件损坏时给出可识别错误', () async {
      await File('${directory.path}/ai_settings.json')
          .writeAsString('{invalid');
      final store = FileAiSettingsStore(directory.path);

      await expectLater(store.load(), throwsA(isA<AiSettingsStoreException>()));
    });

    test('保存内容是可再次解析的 JSON', () async {
      final store = FileAiSettingsStore(directory.path);
      await store.save(
        const AiSettings(
          baseUrl: 'https://api.example.com/v1',
          model: 'vision-model',
          apiKey: '',
        ),
      );

      final contents = await File('${directory.path}/ai_settings.json')
          .readAsString();
      final json = jsonDecode(contents) as Map<String, dynamic>;
      expect(json['base_url'], 'https://api.example.com/v1');
      expect(json['model'], 'vision-model');
      expect(json['api_key'], '');
    });
  });
}
