import 'package:material_ui/material_ui.dart';

import '../domain/ai.dart';
import '../services/ai_settings_store.dart';
import 'widgets/svg_icon.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({
    super.key,
    required this.store,
    this.popAfterSave = false,
  });

  final AiSettingsStore store;
  final bool popAfterSave;

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _baseUrlController = TextEditingController();
  final _modelController = TextEditingController();
  final _apiKeyController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _obscureApiKey = true;
  String? _loadError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await widget.store.load();
      if (!mounted) {
        return;
      }
      if (settings != null) {
        _baseUrlController.text = settings.baseUrl;
        _modelController.text = settings.model;
        _apiKeyController.text = settings.apiKey;
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = '无法读取现有 AI 配置');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) {
      return;
    }

    final settings = AiSettings(
      baseUrl: _baseUrlController.text.trim(),
      model: _modelController.text.trim(),
      apiKey: _apiKeyController.text.trim(),
    );
    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      await widget.store.save(settings);
      if (!mounted) {
        return;
      }
      if (widget.popAfterSave) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _saving = false);
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(const SnackBar(content: Text('AI 设置已保存')));
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '保存失败，请检查应用数据目录权限后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回主页',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const SvgIcon(
            'assets/icons/back.svg',
            size: 22,
            semanticLabel: '返回主页',
          ),
        ),
        title: const Text('AI 设置'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '使用 OpenAI 兼容的视觉模型接口整理文字和图片。',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                        if (_loadError != null) ...[
                          const SizedBox(height: 16),
                          _MessageBanner(
                            message: '$_loadError，继续保存将覆盖原配置。',
                            isError: true,
                          ),
                        ],
                        const SizedBox(height: 22),
                        TextFormField(
                          key: const ValueKey('ai-base-url-field'),
                          controller: _baseUrlController,
                          enabled: !_saving,
                          keyboardType: TextInputType.text,
                          decoration: const InputDecoration(
                            labelText: 'base url',
                            hintText: 'https://api.example.com/v1',
                            helperText: '自动在末尾拼接 /chat/completions',
                            helperMaxLines: 2,
                          ),
                          validator: AiSettingsValidator.validateBaseUrl,
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          key: const ValueKey('ai-model-field'),
                          controller: _modelController,
                          enabled: !_saving,
                          keyboardType: TextInputType.text,
                          decoration: const InputDecoration(
                            labelText: 'model(VLM)',
                            hintText: '视觉模型名称',
                          ),
                          validator: AiSettingsValidator.validateModel,
                        ),
                        const SizedBox(height: 18),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _apiKeyController,
                          builder: (context, value, _) {
                            return Stack(
                              children: [
                                TextFormField(
                                  key: const ValueKey('ai-api-key-field'),
                                  controller: _apiKeyController,
                                  enabled: !_saving,
                                  keyboardType: TextInputType.text,
                                  obscureText: false,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: _obscureApiKey
                                        ? Colors.transparent
                                        : theme.colorScheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: 'api key',
                                    suffixIconConstraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 44,
                                    ),
                                    suffixIcon: IconButton(
                                      key: const ValueKey(
                                        'ai-api-key-visibility-button',
                                      ),
                                      tooltip: _obscureApiKey
                                          ? '显示 api key'
                                          : '隐藏 api key',
                                      onPressed: _saving
                                          ? null
                                          : () {
                                              setState(
                                                () => _obscureApiKey =
                                                    !_obscureApiKey,
                                              );
                                            },
                                      icon: SvgIcon(
                                        _obscureApiKey
                                            ? 'assets/icons/eye.svg'
                                            : 'assets/icons/eye_off.svg',
                                        size: 20,
                                        semanticLabel: _obscureApiKey
                                            ? '显示'
                                            : '隐藏',
                                      ),
                                    ),
                                  ),
                                ),
                                if (_obscureApiKey)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          14,
                                          13,
                                          52,
                                          13,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            List.filled(
                                              value.text.runes.length,
                                              '•',
                                            ).join(),
                                            key: const ValueKey(
                                              'ai-api-key-mask',
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.clip,
                                            style: theme.textTheme.bodyLarge
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        if (_saveError != null) ...[
                          const SizedBox(height: 16),
                          _MessageBanner(message: _saveError!, isError: true),
                        ],
                        const SizedBox(height: 26),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: const Text('取消'),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              key: const ValueKey('ai-settings-save-button'),
                              onPressed: _saving ? null : _save,
                              child: Text(_saving ? '保存中…' : '保存'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(message, style: TextStyle(color: color, height: 1.4)),
    );
  }
}
