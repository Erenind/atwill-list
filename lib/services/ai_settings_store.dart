import 'dart:convert';
import 'dart:io';

import '../domain/ai.dart';

abstract interface class AiSettingsStore {
  Future<AiSettings?> load();

  Future<void> save(AiSettings settings);
}

class AiSettingsStoreException implements Exception {
  const AiSettingsStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FileAiSettingsStore implements AiSettingsStore {
  FileAiSettingsStore(String directoryPath)
    : _directory = Directory(directoryPath);

  final Directory _directory;

  File get _file => File('${_directory.path}/ai_settings.json');

  @override
  Future<AiSettings?> load() async {
    final file = _file;
    if (!await file.exists()) {
      return null;
    }

    try {
      final contents = await file.readAsString();
      final json = jsonDecode(contents);
      if (json is! Map<String, dynamic>) {
        throw const FormatException('AI 配置文件不是 JSON 对象');
      }
      return AiSettings.fromJson(json);
    } on FormatException catch (error) {
      throw AiSettingsStoreException('无法读取 AI 配置：${error.message}');
    } on FileSystemException catch (error) {
      throw AiSettingsStoreException('无法读取 AI 配置：${error.message}');
    }
  }

  @override
  Future<void> save(AiSettings settings) async {
    await _directory.create(recursive: true);
    final file = _file;
    final temporaryFile = File('${file.path}.tmp');

    try {
      await temporaryFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(settings.toJson()),
        flush: true,
      );
      await _restrictFilePermissions(temporaryFile.path);
      await temporaryFile.rename(file.path);
      await _restrictFilePermissions(file.path);
    } on FileSystemException catch (error) {
      if (await temporaryFile.exists()) {
        await temporaryFile.delete();
      }
      throw AiSettingsStoreException('无法保存 AI 配置：${error.message}');
    }
  }

  Future<void> _restrictFilePermissions(String path) async {
    if (!Platform.isLinux) {
      return;
    }
    try {
      await Process.run('chmod', ['600', path]);
    } on ProcessException {
      // The file still remains inside the application's private directory.
    }
  }
}
