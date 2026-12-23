import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/event.dart';
import '../services/csv_exporter.dart';
import '../services/file_save_dialog.dart';
import '../state/event_controller.dart';
import 'widgets/confirm_delete_dialog.dart';
import 'widgets/svg_icon.dart';

class DatabasePage extends StatefulWidget {
  const DatabasePage({super.key, required this.controller});

  final EventController controller;

  @override
  State<DatabasePage> createState() => _DatabasePageState();
}

class _DatabasePageState extends State<DatabasePage> {
  static const double _tableMinimumWidth = 1168;

  final _horizontalController = ScrollController();
  final _verticalController = ScrollController();
  final _fileSaveDialog = const FileSaveDialog();

  bool _exporting = false;

  @override
  void dispose() {
    _horizontalController.dispose();
    _verticalController.dispose();
    super.dispose();
  }

  Future<void> _restoreEvent(EventItem event) async {
    try {
      await widget.controller.setCompleted(event.id, false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已恢复为未完成')));
      }
    } catch (_) {
      _showMessage('操作失败，请重试', isError: true);
    }
  }

  Future<void> _deleteEvent(EventItem event) async {
    final confirmed = await confirmDeleteEvent(
      context,
      eventTitle: event.title,
    );
    if (!confirmed) {
      return;
    }

    try {
      await widget.controller.deleteEvent(event.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已删除')));
      }
    } catch (_) {
      _showMessage('操作失败，请重试', isError: true);
    }
  }

  Future<void> _exportCsv() async {
    if (_exporting) {
      return;
    }
    setState(() => _exporting = true);

    try {
      final suggestedName = CsvExporter.suggestedFileName(DateTime.now());
      final selectedPath = await _fileSaveDialog.chooseCsvDestination(
        suggestedName,
      );
      if (selectedPath == null) {
        return;
      }

      final outputPath = selectedPath.toLowerCase().endsWith('.csv')
          ? selectedPath
          : '$selectedPath.csv';
      final bytes = CsvExporter.buildBytes(widget.controller.events);
      await File(outputPath).writeAsBytes(bytes, flush: true);

      if (mounted) {
        _showMessage('已导出到 $outputPath');
      }
    } catch (_) {
      _showMessage('导出失败，请重试', isError: true);
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回主页',
          onPressed: () => Navigator.of(context).pop(),
          icon: const SvgIcon(
            'assets/icons/back.svg',
            size: 22,
            semanticLabel: '返回主页',
          ),
        ),
        title: const Text('数据库'),
        actions: [
          TextButton(
            key: const ValueKey('export-csv-button'),
            onPressed: _exporting ? null : _exportCsv,
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurface,
            ),
            child: Text(_exporting ? '导出中…' : '导出 CSV'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final events = widget.controller.events;
          if (events.isEmpty) {
            return Center(
              child: Text(
                '数据库中暂无记录',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final tableWidth = math.max(
                _tableMinimumWidth,
                constraints.maxWidth,
              );
              return Scrollbar(
                controller: _horizontalController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _horizontalController,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    height: constraints.maxHeight,
                    child: Column(
                      children: [
                        const _TableHeader(),
                        const Divider(),
                        Expanded(
                          child: Scrollbar(
                            controller: _verticalController,
                            child: ListView.builder(
                              controller: _verticalController,
                              itemCount: events.length,
                              itemBuilder: (context, index) {
                                final event = events[index];
                                return _TableRow(
                                  key: ValueKey('database-row-${event.id}'),
                                  event: event,
                                  onRestore: event.completed
                                      ? () => _restoreEvent(event)
                                      : null,
                                  onDelete: () => _deleteEvent(event),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

abstract final class _ColumnWidths {
  static const date = 118.0;
  static const start = 90.0;
  static const end = 90.0;
  static const title = 220.0;
  static const details = 360.0;
  static const completed = 100.0;
  static const actions = 190.0;
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = theme.colorScheme.surfaceContainerHighest.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.35 : 0.45,
    );
    final style = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );

    return Container(
      height: 46,
      color: background,
      child: Row(
        children: [
          _TableCell(
            width: _ColumnWidths.date,
            child: Text('日期', style: style),
          ),
          _TableCell(
            width: _ColumnWidths.start,
            child: Text('开始时间', style: style),
          ),
          _TableCell(
            width: _ColumnWidths.end,
            child: Text('结束时间', style: style),
          ),
          _TableCell(
            width: _ColumnWidths.title,
            child: Text('标题', style: style),
          ),
          _TableCell(
            width: _ColumnWidths.details,
            child: Text('详细', style: style),
          ),
          _TableCell(
            width: _ColumnWidths.completed,
            child: Text('已完成', style: style),
          ),
          _TableCell(
            width: _ColumnWidths.actions,
            child: Text('操作', style: style),
          ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    super.key,
    required this.event,
    required this.onRestore,
    required this.onDelete,
  });

  final EventItem event;
  final VoidCallback? onRestore;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final error = theme.colorScheme.error;
    return Container(
      height: 66,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          _TableCell(width: _ColumnWidths.date, child: Text(event.date)),
          _TableCell(width: _ColumnWidths.start, child: Text(event.startTime)),
          _TableCell(width: _ColumnWidths.end, child: Text(event.endTime)),
          _TableCell(
            width: _ColumnWidths.title,
            child: Tooltip(
              message: event.title,
              child: Text(
                event.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          _TableCell(
            width: _ColumnWidths.details,
            child: Tooltip(
              message: event.details,
              child: Text(
                event.details,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: muted),
              ),
            ),
          ),
          _TableCell(
            width: _ColumnWidths.completed,
            child: Text(
              event.completed ? '已完成' : '未完成',
              style: TextStyle(
                color: event.completed ? muted : theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _TableCell(
            width: _ColumnWidths.actions,
            child: Row(
              children: [
                if (onRestore != null)
                  _TableAction(
                    label: '恢复',
                    assetName: 'assets/icons/restore.svg',
                    onPressed: onRestore!,
                  ),
                _TableAction(
                  label: '删除',
                  assetName: 'assets/icons/delete.svg',
                  color: error,
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );
  }
}

class _TableAction extends StatelessWidget {
  const _TableAction({
    required this.label,
    required this.assetName,
    required this.onPressed,
    this.color,
  });

  final String label;
  final String assetName;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? Theme.of(context).colorScheme.onSurface;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: effectiveColor,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 38),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgIcon(assetName, size: 16, color: effectiveColor),
          const SizedBox(width: 5),
          Text(label),
        ],
      ),
    );
  }
}
