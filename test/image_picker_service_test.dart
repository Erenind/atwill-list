import 'dart:io';

import 'package:atwill_list/services/image_picker_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.atwill.list/file_dialog');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('解析 Android 返回的图片路径和原生提示', () async {
    final directory = await Directory.systemTemp.createTemp(
      'atwill-list-picker-test.',
    );
    addTearDown(() => directory.delete(recursive: true));
    final png = File('${directory.path}/note.png');
    await png.writeAsBytes([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    final invalid = File('${directory.path}/notes.txt');
    await invalid.writeAsString('not an image');

    MethodCall? receivedCall;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          receivedCall = call;
          return {
            'paths': [png.path, invalid.path],
            'notices': ['原生层提示'],
          };
        });

    final result = await const MethodChannelImagePicker().pickImages(
      maxCount: 4,
    );

    expect(receivedCall?.method, 'pickImages');
    expect(receivedCall?.arguments['maxCount'], 4);
    expect(result.images, hasLength(1));
    expect(result.images.single.name, 'note.png');
    expect(result.notices, contains('原生层提示'));
    expect(result.notices, contains(contains('不是受支持的 JPEG、PNG 或 WebP')));
  });
}
