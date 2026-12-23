import 'dart:io';

import 'package:flutter/services.dart';

class FileSaveDialog {
  const FileSaveDialog();

  static const MethodChannel _channel = MethodChannel(
    'com.atwill.list/file_dialog',
  );

  Future<String?> saveCsv({
    required String suggestedName,
    required List<int> bytes,
  }) async {
    if (Platform.isAndroid) {
      return _channel.invokeMethod<String>('saveCsv', {
        'suggestedName': suggestedName,
        'bytes': Uint8List.fromList(bytes),
      });
    }

    final selectedPath = await _channel.invokeMethod<String>('saveCsv', {
      'suggestedName': suggestedName,
    });
    if (selectedPath == null) {
      return null;
    }

    final outputPath = selectedPath.toLowerCase().endsWith('.csv')
        ? selectedPath
        : '$selectedPath.csv';
    await File(outputPath).writeAsBytes(bytes, flush: true);
    return outputPath;
  }
}
