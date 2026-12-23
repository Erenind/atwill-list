import 'package:flutter/services.dart';

class FileSaveDialog {
  const FileSaveDialog();

  static const MethodChannel _channel = MethodChannel(
    'com.atwill.list/file_dialog',
  );

  Future<String?> chooseCsvDestination(String suggestedName) {
    return _channel.invokeMethod<String>('saveCsv', {
      'suggestedName': suggestedName,
    });
  }
}
