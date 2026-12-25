import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/ai.dart';
import '../domain/event.dart';
import '../services/ai_assistant.dart';
import '../services/image_picker_service.dart';
import 'widgets/svg_icon.dart';

class AiDialogResult {
  const AiDialogResult.added(this.addedCount) : openSettings = false;

  const AiDialogResult.openSettings() : addedCount = null, openSettings = true;

  final int? addedCount;
  final bool openSettings;
}

Future<AiDialogResult?> showAiAssistDialog(
  BuildContext context, {
  required AiSettings? settings,
  required String? settingsError,
  required AiAssistant assistant,
  required ImagePickerService imagePicker,
  required Future<void> Function(List<EventDraft> drafts) onAddEvents,
}) {
  return showDialog<AiDialogResult>(
    context: context,
    builder: (context) => _AiAssistDialog(
      settings: settings,
      settingsError: settingsError,
      assistant: assistant,
      imagePicker: imagePicker,
      onAddEvents: onAddEvents,
    ),
  );
}

enum _AiDialogStage { input, loading, review }

class _AiAssistDialog extends StatefulWidget {
  const _AiAssistDialog({
    required this.settings,
    required this.settingsError,
    required this.assistant,
    required this.imagePicker,
    required this.onAddEvents,
  });

  final AiSettings? settings;
  final String? settingsError;
  final AiAssistant assistant;
  final ImagePickerService imagePicker;
  final Future<void> Function(List<EventDraft> drafts) onAddEvents;

  @override
  State<_AiAssistDialog> createState() => _AiAssistDialogState();
}

class _AiAssistDialogState extends State<_AiAssistDialog> {
  final _textController = TextEditingController();
  final _reviewFormKey = GlobalKey<FormState>();

  final List<AiInputImage> _images = [];
  final List<_EditableEvent> _events = [];

  _AiDialogStage _stage = _AiDialogStage.input;
  AiRequestCancellation? _activeRequest;
  String? _inputError;
  String? _reviewError;
  bool _saving = false;

  bool get _canSend =>
      _textController.text.trim().isNotEmpty || _images.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _textController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _activeRequest?.cancel();
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _disposeEvents();
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _disposeEvents() {
    for (final event in _events) {
      event.dispose();
    }
    _events.clear();
  }

  Future<void> _pickImages() async {
    final remaining = AiSettingsValidator.maxImageCount - _images.length;
    if (remaining <= 0) {
      setState(() {
        _inputError = '单次最多添加 ${AiSettingsValidator.maxImageCount} 张图片';
      });
      return;
    }

    try {
      final result = await widget.imagePicker.pickImages(maxCount: remaining);
      if (!mounted || result.images.isEmpty && result.notices.isEmpty) {
        return;
      }
      setState(() {
        final notices = List<String>.of(result.notices);
        final accepted = <AiInputImage>[];
        for (final image in result.images) {
          final duplicate =
              _images.any(
                (existing) => listEquals(existing.bytes, image.bytes),
              ) ||
              accepted.any(
                (existing) => listEquals(existing.bytes, image.bytes),
              );
          if (duplicate) {
            notices.add('${image.name} 与已选图片重复，已忽略');
          } else {
            accepted.add(image);
          }
        }
        _images.addAll(accepted);
        _inputError = notices.isEmpty ? null : notices.join('\n');
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _inputError = error is ImagePickerException
              ? error.message
              : '无法打开图片选择窗口，请重试';
        });
      }
    }
  }

  Future<void> _send() async {
    if (!_canSend || _activeRequest != null || widget.settings == null) {
      return;
    }

    final cancellation = AiRequestCancellation();
    setState(() {
      _activeRequest = cancellation;
      _stage = _AiDialogStage.loading;
      _inputError = null;
    });

    try {
      final drafts = await widget.assistant.extract(
        settings: widget.settings!,
        text: _textController.text,
        images: List.unmodifiable(_images),
        now: DateTime.now(),
        cancellation: cancellation,
      );
      if (!mounted || cancellation.isCancelled) {
        return;
      }
      if (drafts.isEmpty) {
        setState(() {
          _stage = _AiDialogStage.input;
          _inputError = '未识别到可添加的事件，请补充或修改输入后重试';
        });
        return;
      }

      _disposeEvents();
      _events.addAll(drafts.map(_EditableEvent.new));
      setState(() {
        _stage = _AiDialogStage.review;
        _reviewError = null;
      });
    } on AiRequestCancelledException {
      // Stopping the request already returned the dialog to the input stage.
    } on AiAssistantException catch (error) {
      if (mounted) {
        setState(() {
          _stage = _AiDialogStage.input;
          _inputError = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _stage = _AiDialogStage.input;
          _inputError = '整理失败，请重试';
        });
      }
    } finally {
      if (mounted && identical(_activeRequest, cancellation)) {
        setState(() => _activeRequest = null);
      }
    }
  }

  void _stopRequest() {
    _activeRequest?.cancel();
    setState(() {
      _activeRequest = null;
      _stage = _AiDialogStage.input;
    });
  }

  void _returnToInput() {
    final events = List<_EditableEvent>.of(_events);
    setState(() {
      _events.clear();
      _reviewError = null;
      _stage = _AiDialogStage.input;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final event in events) {
        event.dispose();
      }
    });
  }

  void _removeImage(int index) {
    setState(() {
      _images.removeAt(index);
      _inputError = null;
    });
  }

  void _removeEvent(int index) {
    late final _EditableEvent removed;
    setState(() {
      removed = _events.removeAt(index);
      _reviewError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Future<void> _confirmAdd() async {
    if (_saving || _events.isEmpty) {
      return;
    }
    final valid = _reviewFormKey.currentState?.validate() ?? false;
    if (!valid) {
      setState(() => _reviewError = '请修正标出的字段后再确认添加');
      return;
    }

    final drafts = _events
        .map((event) => event.toDraft())
        .toList(growable: false);
    setState(() {
      _saving = true;
      _reviewError = null;
    });

    try {
      await widget.onAddEvents(drafts);
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pop(AiDialogResult.added(drafts.length));
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _reviewError = '添加失败，请重试';
        });
      }
    }
  }

  String get _title {
    if (widget.settings == null) {
      return 'AI整理';
    }
    return switch (_stage) {
      _AiDialogStage.review => '确认整理结果',
      _ => 'AI整理',
    };
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final width = math.min(640.0, math.max(280.0, screenSize.width - 40));
    final preferredHeight = switch ((widget.settings, _stage)) {
      (null, _) => 340.0,
      (_, _AiDialogStage.input) when _images.isEmpty && _inputError == null =>
        280.0,
      (_, _AiDialogStage.input) when _images.isEmpty => 340.0,
      (_, _AiDialogStage.input) => 430.0,
      (_, _AiDialogStage.loading) => 320.0,
      (_, _AiDialogStage.review) => 660.0,
    };
    final maximumHeight = math.max(280.0, screenSize.height * 0.86);
    final height = math.min(preferredHeight, maximumHeight);

    return PopScope(
      canPop: !_saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(20),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: width,
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DialogHeader(
                title: _title,
                canClose: !_saving,
                onClose: () => Navigator.of(context).pop(),
              ),
              Expanded(child: _buildBody(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (widget.settings == null) {
      return _buildSetupBody(context);
    }
    return switch (_stage) {
      _AiDialogStage.input => _buildInputBody(context),
      _AiDialogStage.loading => _buildLoadingBody(context),
      _AiDialogStage.review => _buildReviewBody(context),
    };
  }

  Widget _buildSetupBody(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgIcon(
              'assets/icons/ai.svg',
              size: 44,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              '请先完成 AI 设置',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.settingsError ?? '填写 base url 和 model 后即可开始整理。',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              key: const ValueKey('ai-open-settings-button'),
              onPressed: () {
                Navigator.of(context).pop(const AiDialogResult.openSettings());
              },
              child: const Text('打开 AI 设置'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBody(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = AiSettingsValidator.maxImageCount - _images.length;
    return Column(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Focus(
                  onKeyEvent: (node, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.enter &&
                        HardwareKeyboard.instance.isControlPressed) {
                      unawaited(_send());
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    key: const ValueKey('ai-input-field'),
                    controller: _textController,
                    autofocus: true,
                    expands: true,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    textAlignVertical: TextAlignVertical.top,
                    decoration: const InputDecoration(
                      hintText: '文字，图片，Enter换行',
                      alignLabelWithHint: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      contentPadding: EdgeInsets.fromLTRB(22, 20, 22, 12),
                    ),
                  ),
                ),
              ),
              if (_images.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 196),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var index = 0; index < _images.length; index++)
                          _ImagePreview(
                            image: _images[index],
                            onRemove: () => _removeImage(index),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_inputError != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 112),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                    child: Text(
                      _inputError!,
                      key: const ValueKey('ai-input-message'),
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              Tooltip(
                message: remaining == 0
                    ? '已达到图片数量上限'
                    : '添加图片（最多 ${AiSettingsValidator.maxImageCount} 张）',
                child: IconButton(
                  key: const ValueKey('ai-add-image-button'),
                  onPressed: remaining == 0 ? null : _pickImages,
                  icon: const SvgIcon('assets/icons/add.svg', size: 22),
                ),
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(width: 2),
                Text(
                  '${_images.length}/${AiSettingsValidator.maxImageCount}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const Spacer(),
              IconButton.filled(
                key: const ValueKey('ai-send-button'),
                tooltip: '发送',
                onPressed: _canSend ? _send : null,
                style: IconButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  disabledBackgroundColor:
                      theme.colorScheme.surfaceContainerHighest,
                  disabledForegroundColor: theme.colorScheme.onSurface
                      .withValues(alpha: 0.38),
                ),
                icon: const SvgIcon(
                  'assets/icons/send.svg',
                  size: 22,
                  semanticLabel: '发送',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingBody(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 18),
            Text(
              '正在整理…',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 22),
            OutlinedButton(
              key: const ValueKey('ai-stop-button'),
              onPressed: _stopRequest,
              child: const Text('停止'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewBody(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: Form(
            key: _reviewFormKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '已整理出 ${_events.length} 条事件。可修改或移除，所有字段校验通过后一次性添加。',
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_events.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Text(
                        '已移除全部事件，请返回修改输入或关闭对话框。',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (var index = 0; index < _events.length; index++) ...[
                    _ReviewEventCard(
                      key: ValueKey(
                        'ai-review-event-${_events[index].instanceId}',
                      ),
                      index: index,
                      event: _events[index],
                      enabled: !_saving,
                      onRemove: () => _removeEvent(index),
                    ),
                    if (index != _events.length - 1) const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (_reviewError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _reviewError!,
                key: const ValueKey('ai-review-message'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 14, 10),
          child: Row(
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(108, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                onPressed: _saving ? null : _returnToInput,
                child: const Text('返回修改'),
              ),
              const Spacer(),
              FilledButton(
                key: const ValueKey('ai-confirm-add-button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(120, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                onPressed: _saving || _events.isEmpty ? null : _confirmAdd,
                child: Text(_saving ? '添加中…' : '确认添加'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DialogHeader extends StatelessWidget {
  const _DialogHeader({
    required this.title,
    required this.canClose,
    required this.onClose,
  });

  final String title;
  final bool canClose;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 10, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            key: const ValueKey('ai-close-button'),
            tooltip: '关闭',
            onPressed: canClose ? onClose : null,
            icon: const SvgIcon(
              'assets/icons/close.svg',
              size: 21,
              semanticLabel: '关闭',
            ),
          ),
        ],
      ),
    );
  }
}

class _ImagePreview extends StatelessWidget {
  const _ImagePreview({required this.image, required this.onRemove});

  final AiInputImage image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 88,
      height: 88,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Image.memory(
                image.bytes,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Center(
                  child: Text('无法预览', style: theme.textTheme.bodySmall),
                ),
              ),
            ),
          ),
          Positioned(
            top: 3,
            right: 3,
            child: Tooltip(
              message: '移除 ${image.name}',
              child: Material(
                color: theme.colorScheme.surface.withValues(alpha: 0.92),
                shape: const CircleBorder(),
                elevation: 1,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onRemove,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: SvgIcon(
                      'assets/icons/close.svg',
                      size: 14,
                      semanticLabel: '移除 ${image.name}',
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewEventCard extends StatelessWidget {
  const _ReviewEventCard({
    super.key,
    required this.index,
    required this.event,
    required this.enabled,
    required this.onRemove,
  });

  final int index;
  final _EditableEvent event;
  final bool enabled;
  final VoidCallback onRemove;

  Future<void> _pickDate(BuildContext context) async {
    final current = EventValidator.parseDate(event.date.text);
    final selected = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (selected != null && context.mounted) {
      event.date.text = _formatDate(selected);
    }
  }

  Future<void> _pickTime({
    required BuildContext context,
    required TextEditingController controller,
    required String label,
  }) async {
    final currentMinutes = EventValidator.parseTimeToMinutes(controller.text);
    final initialTime = currentMinutes == null
        ? TimeOfDay.now()
        : TimeOfDay(hour: currentMinutes ~/ 60, minute: currentMinutes % 60);
    final selected = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: label,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (selected != null && context.mounted) {
      controller.text = _formatTime(selected);
    }
  }

  String? _validateEnd(String? value) {
    final rangeError = EventValidator.validateEndTime(event.start.text, value);
    if (rangeError == '结束时间必须晚于开始时间') {
      return rangeError;
    }
    return EventValidator.validateTime(value, label: '结束时间');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '事件 ${index + 1}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: ValueKey('ai-remove-event-button-$index'),
                  tooltip: '移除此条',
                  onPressed: enabled ? onRemove : null,
                  icon: SvgIcon(
                    'assets/icons/delete.svg',
                    size: 20,
                    color: enabled ? theme.colorScheme.error : null,
                    semanticLabel: '移除此条',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: ValueKey('ai-date-field-$index'),
              controller: event.date,
              enabled: enabled,
              decoration: InputDecoration(
                labelText: '日期',
                hintText: 'yyyy-mm-dd',
                suffixIcon: IconButton(
                  tooltip: '选择日期',
                  onPressed: enabled ? () => _pickDate(context) : null,
                  icon: const SvgIcon('assets/icons/calendar.svg'),
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: 44,
                ),
              ),
              inputFormatters: [LengthLimitingTextInputFormatter(10)],
              validator: EventValidator.validateDate,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final startField = _buildTimeField(
                  context,
                  key: ValueKey('ai-start-field-$index'),
                  controller: event.start,
                  label: '开始时间',
                  tooltip: '选择开始时间',
                  onPick: () => _pickTime(
                    context: context,
                    controller: event.start,
                    label: '选择开始时间',
                  ),
                  validator: (value) =>
                      EventValidator.validateTime(value, label: '开始时间'),
                );
                final endField = _buildTimeField(
                  context,
                  key: ValueKey('ai-end-field-$index'),
                  controller: event.end,
                  label: '结束时间',
                  tooltip: '选择结束时间',
                  onPick: () => _pickTime(
                    context: context,
                    controller: event.end,
                    label: '选择结束时间',
                  ),
                  validator: _validateEnd,
                );

                if (constraints.maxWidth < 360) {
                  return Column(
                    children: [
                      startField,
                      const SizedBox(height: 12),
                      endField,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: startField),
                    const SizedBox(width: 10),
                    Expanded(child: endField),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey('ai-title-field-$index'),
              controller: event.title,
              enabled: enabled,
              decoration: const InputDecoration(labelText: '标题'),
              textInputAction: TextInputAction.next,
              validator: EventValidator.validateTitle,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey('ai-details-field-$index'),
              controller: event.details,
              enabled: enabled,
              decoration: const InputDecoration(
                labelText: '详细',
                alignLabelWithHint: true,
              ),
              minLines: 2,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeField(
    BuildContext context, {
    required Key key,
    required TextEditingController controller,
    required String label,
    required String tooltip,
    required VoidCallback onPick,
    required FormFieldValidator<String> validator,
  }) {
    return TextFormField(
      key: key,
      controller: controller,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'hh:mm',
        suffixIcon: IconButton(
          tooltip: tooltip,
          onPressed: enabled ? onPick : null,
          icon: const SvgIcon('assets/icons/clock.svg'),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 44,
          minHeight: 44,
        ),
      ),
      inputFormatters: [LengthLimitingTextInputFormatter(5)],
      validator: validator,
    );
  }
}

class _EditableEvent {
  static int _nextInstanceId = 0;

  _EditableEvent(EventDraft draft)
    : instanceId = _nextInstanceId++,
      date = TextEditingController(text: draft.date),
      start = TextEditingController(text: draft.startTime),
      end = TextEditingController(text: draft.endTime),
      title = TextEditingController(text: draft.title),
      details = TextEditingController(text: draft.details);

  final int instanceId;
  final TextEditingController date;
  final TextEditingController start;
  final TextEditingController end;
  final TextEditingController title;
  final TextEditingController details;

  EventDraft toDraft() {
    return EventDraft(
      date: date.text.trim(),
      startTime: start.text.trim(),
      endTime: end.text.trim(),
      title: title.text.trim(),
      details: details.text,
    );
  }

  void dispose() {
    date.dispose();
    start.dispose();
    end.dispose();
    title.dispose();
    details.dispose();
  }
}

String _formatDate(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${value.year.toString().padLeft(4, '0')}-'
      '${twoDigits(value.month)}-${twoDigits(value.day)}';
}

String _formatTime(TimeOfDay value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(value.hour)}:${twoDigits(value.minute)}';
}
