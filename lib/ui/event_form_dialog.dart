import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/event.dart';
import 'widgets/svg_icon.dart';

Future<void> showEventFormDialog(
  BuildContext context, {
  EventItem? initialEvent,
  required Future<void> Function(EventDraft draft) onSave,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _EventFormDialog(initialEvent: initialEvent, onSave: onSave),
  );
}

class _EventFormDialog extends StatefulWidget {
  const _EventFormDialog({required this.initialEvent, required this.onSave});

  final EventItem? initialEvent;
  final Future<void> Function(EventDraft draft) onSave;

  @override
  State<_EventFormDialog> createState() => _EventFormDialogState();
}

class _EventFormDialogState extends State<_EventFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _dateController;
  late final TextEditingController _startController;
  late final TextEditingController _endController;
  late final TextEditingController _titleController;
  late final TextEditingController _detailsController;

  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEvent;
    _dateController = TextEditingController(
      text: initial?.date ?? _formatDate(DateTime.now()),
    );
    _startController = TextEditingController(text: initial?.startTime ?? '');
    _endController = TextEditingController(text: initial?.endTime ?? '');
    _titleController = TextEditingController(text: initial?.title ?? '');
    _detailsController = TextEditingController(text: initial?.details ?? '');
  }

  @override
  void dispose() {
    _dateController.dispose();
    _startController.dispose();
    _endController.dispose();
    _titleController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final current = EventValidator.parseDate(_dateController.text);
    final selected = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (selected != null) {
      _dateController.text = _formatDate(selected);
    }
  }

  Future<void> _pickTime({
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
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (selected != null) {
      controller.text = _formatTime(selected);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) {
      return;
    }

    final draft = EventDraft(
      date: _dateController.text,
      startTime: _startController.text,
      endTime: _endController.text,
      title: _titleController.text.trim(),
      details: _detailsController.text,
    );

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      await widget.onSave(draft);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '保存失败，请重试';
        });
      }
    }
  }

  String? _validateEnd(String? value) {
    final error = EventValidator.validateEndTime(_startController.text, value);
    if (error == '结束时间必须晚于开始时间') {
      return error;
    }
    return EventValidator.validateTime(value, label: '结束时间');
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initialEvent != null;
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    editing ? '编辑事件' : '添加事件',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: const ValueKey('event-date-field'),
                    controller: _dateController,
                    decoration: InputDecoration(
                      labelText: '日期',
                      hintText: 'yyyy-mm-dd',
                      suffixIcon: IconButton(
                        tooltip: '选择日期',
                        onPressed: _saving ? null : _pickDate,
                        icon: const SvgIcon('assets/icons/calendar.svg'),
                      ),
                      suffixIconConstraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                    ),
                    inputFormatters: [LengthLimitingTextInputFormatter(10)],
                    validator: EventValidator.validateDate,
                    enabled: !_saving,
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final startField = _buildTimeField(
                        key: const ValueKey('event-start-field'),
                        controller: _startController,
                        label: '开始时间',
                        helperText: '可留空',
                        hint: 'hh:mm',
                        tooltip: '选择开始时间',
                        onPick: () => _pickTime(
                          controller: _startController,
                          label: '选择开始时间',
                        ),
                        validator: (value) =>
                            EventValidator.validateTime(value, label: '开始时间'),
                      );
                      final endField = _buildTimeField(
                        key: const ValueKey('event-end-field'),
                        controller: _endController,
                        label: '结束时间',
                        helperText: '可留空',
                        hint: 'hh:mm',
                        tooltip: '选择结束时间',
                        onPick: () => _pickTime(
                          controller: _endController,
                          label: '选择结束时间',
                        ),
                        validator: _validateEnd,
                      );

                      if (constraints.maxWidth < 330) {
                        return Column(
                          children: [
                            startField,
                            const SizedBox(height: 14),
                            endField,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: startField),
                          const SizedBox(width: 12),
                          Expanded(child: endField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('event-title-field'),
                    controller: _titleController,
                    decoration: const InputDecoration(labelText: '标题'),
                    textInputAction: TextInputAction.next,
                    validator: EventValidator.validateTitle,
                    enabled: !_saving,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('event-details-field'),
                    controller: _detailsController,
                    decoration: const InputDecoration(
                      labelText: '详细',
                      alignLabelWithHint: true,
                    ),
                    minLines: 4,
                    maxLines: 8,
                    keyboardType: TextInputType.multiline,
                    enabled: !_saving,
                  ),
                  if (_saveError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _saveError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('event-save-button'),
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

  Widget _buildTimeField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String helperText,
    required String hint,
    required String tooltip,
    required VoidCallback onPick,
    required FormFieldValidator<String> validator,
  }) {
    return TextFormField(
      key: key,
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        hintText: hint,
        suffixIcon: IconButton(
          tooltip: tooltip,
          onPressed: _saving ? null : onPick,
          icon: const SvgIcon('assets/icons/clock.svg'),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 44,
          minHeight: 44,
        ),
      ),
      inputFormatters: [LengthLimitingTextInputFormatter(5)],
      validator: validator,
      enabled: !_saving,
    );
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
