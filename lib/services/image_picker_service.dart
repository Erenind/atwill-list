import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/ai.dart';

abstract interface class ImagePickerService {
  Future<ImagePickResult> pickImages({required int maxCount});
}

class ImagePickerException implements Exception {
  const ImagePickerException(this.message);

  final String message;

  @override
  String toString() => message;
}

class MethodChannelImagePicker implements ImagePickerService {
  const MethodChannelImagePicker();

  static const MethodChannel _channel = MethodChannel(
    'com.atwill.list/file_dialog',
  );

  @override
  Future<ImagePickResult> pickImages({required int maxCount}) async {
    if (maxCount <= 0) {
      return const ImagePickResult(images: []);
    }

    final Object? response;
    try {
      response = await _channel.invokeMethod<Object?>('pickImages', {
        'maxCount': maxCount,
      });
    } on PlatformException catch (error) {
      throw ImagePickerException(error.message ?? '无法打开图片选择窗口');
    } on MissingPluginException {
      throw const ImagePickerException('当前平台尚未接入图片选择窗口');
    }

    if (response == null) {
      return const ImagePickResult(images: []);
    }

    List<Object?> rawPaths = const [];
    final notices = <String>[];
    if (response is List) {
      rawPaths = response;
    } else if (response is Map) {
      final paths = response['paths'];
      if (paths is List) {
        rawPaths = paths;
      }
      final nativeNotices = response['notices'];
      if (nativeNotices is List) {
        notices.addAll(nativeNotices.whereType<String>());
      }
    } else {
      throw const ImagePickerException('图片选择器返回了无法识别的结果');
    }

    if (rawPaths.isEmpty && notices.isEmpty) {
      return const ImagePickResult(images: []);
    }

    final paths = rawPaths.whereType<String>().toList(growable: false);
    final selectedPaths = paths.take(maxCount);
    final images = <AiInputImage>[];

    if (paths.length > maxCount) {
      notices.add(
        '单次最多 ${AiSettingsValidator.maxImageCount} 张图片，'
        '已忽略多选的 ${paths.length - maxCount} 张',
      );
    }

    for (final path in selectedPaths) {
      final file = File(path);
      final name = _displayName(path);
      try {
        if (!await file.exists()) {
          notices.add('$name 已不存在，已忽略');
          continue;
        }
        final length = await file.length();
        if (length > AiSettingsValidator.maxImageBytes) {
          notices.add('$name 超过 10 MB，已忽略');
          continue;
        }
        final bytes = await file.readAsBytes();
        final mimeType = _detectMimeType(bytes);
        if (mimeType == null) {
          notices.add('$name 不是受支持的 JPEG、PNG 或 WebP 图片，已忽略');
          continue;
        }
        if (images.any((image) => listEquals(image.bytes, bytes))) {
          notices.add('$name 与已选图片重复，已忽略');
          continue;
        }
        images.add(AiInputImage(name: name, mimeType: mimeType, bytes: bytes));
      } on FileSystemException {
        notices.add('无法读取 $name，已忽略');
      }
    }

    return ImagePickResult(images: images, notices: notices);
  }

  String _displayName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final segments = normalized.split('/').where((part) => part.isNotEmpty);
    return segments.isEmpty ? '图片' : segments.last;
  }

  String? _detectMimeType(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }
}
