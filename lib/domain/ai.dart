import 'dart:io';
import 'dart:typed_data';

class AiSettings {
  const AiSettings({
    required this.baseUrl,
    required this.model,
    this.apiKey = '',
  });

  factory AiSettings.fromJson(Map<String, dynamic> json) {
    final baseUrl = json['base_url'];
    final model = json['model'];
    final apiKey = json['api_key'];
    if (baseUrl is! String || model is! String || apiKey is! String) {
      throw const FormatException('AI 配置文件内容无效');
    }
    return AiSettings(baseUrl: baseUrl, model: model, apiKey: apiKey);
  }

  final String baseUrl;
  final String model;
  final String apiKey;

  Map<String, dynamic> toJson() {
    return {'base_url': baseUrl, 'model': model, 'api_key': apiKey};
  }

  String? get validationError {
    final baseUrlError = AiSettingsValidator.validateBaseUrl(baseUrl);
    if (baseUrlError != null) {
      return baseUrlError;
    }
    return AiSettingsValidator.validateModel(model);
  }

  bool get isUsable => validationError == null;

  Uri get chatCompletionsUri {
    if (!isUsable) {
      throw StateError('AI 设置尚未配置完整');
    }
    return AiSettingsValidator.chatCompletionsUri(baseUrl);
  }
}

class AiInputImage {
  const AiInputImage({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;
}

class ImagePickResult {
  const ImagePickResult({required this.images, this.notices = const []});

  final List<AiInputImage> images;
  final List<String> notices;
}

abstract final class AiSettingsValidator {
  static const int maxImageCount = 4;
  static const int maxImageBytes = 10 * 1024 * 1024;

  static String? validateBaseUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return '请填写 base url';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
      return '请输入有效的 HTTP 或 HTTPS 地址';
    }
    if (uri.userInfo.isNotEmpty) {
      return 'base url 中不能包含用户名或密码';
    }
    if (uri.hasQuery || uri.hasFragment) {
      return 'base url 不能包含查询参数或片段';
    }
    if (uri.scheme == 'http' && !_isPrivateHost(uri.host)) {
      return '公网地址必须使用 HTTPS';
    }
    return null;
  }

  static String? validateModel(String? value) {
    if (value == null || value.trim().isEmpty) {
      return '请填写模型名称';
    }
    return null;
  }

  static Uri chatCompletionsUri(String baseUrl) {
    final uri = Uri.parse(baseUrl.trim());
    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (!path.endsWith('/chat/completions')) {
      path = '$path/chat/completions';
    }
    return uri.replace(path: path);
  }

  static bool _isPrivateHost(String host) {
    final normalized = host.toLowerCase();
    if (normalized == 'localhost' ||
        normalized == 'localhost.' ||
        normalized.endsWith('.localhost') ||
        normalized.endsWith('.local')) {
      return true;
    }

    final address = InternetAddress.tryParse(normalized);
    if (address == null) {
      return false;
    }
    if (address.isLoopback || address.isLinkLocal) {
      return true;
    }

    final bytes = address.rawAddress;
    if (bytes.length == 4) {
      if (bytes.every((byte) => byte == 0)) {
        return true;
      }
      return bytes[0] == 10 ||
          (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
          (bytes[0] == 192 && bytes[1] == 168) ||
          (bytes[0] == 169 && bytes[1] == 254);
    }

    if (bytes.length == 16) {
      final isUniqueLocal = (bytes[0] & 0xfe) == 0xfc;
      final isLinkLocal = bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80;
      return isUniqueLocal || isLinkLocal;
    }
    return false;
  }
}
