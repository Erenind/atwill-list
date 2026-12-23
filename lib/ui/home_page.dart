import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/event.dart';
import '../state/event_controller.dart';
import 'database_page.dart';
import 'event_form_dialog.dart';
import 'widgets/confirm_delete_dialog.dart';
import 'widgets/svg_icon.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final EventController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int? _expandedEventId;

  Future<void> _openAddDialog() {
    return showEventFormDialog(context, onSave: widget.controller.addEvent);
  }

  Future<void> _openEditDialog(EventItem event) {
    return showEventFormDialog(
      context,
      initialEvent: event,
      onSave: (draft) => widget.controller.updateEvent(event.id, draft),
    );
  }

  Future<void> _completeEvent(EventItem event) async {
    try {
      await widget.controller.setCompleted(event.id, true);
      if (!mounted) {
        return;
      }
      setState(() => _expandedEventId = null);
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('已标记为完成'),
          duration: const Duration(seconds: 3),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => unawaited(_undoComplete(event.id)),
          ),
        ),
      );
    } catch (_) {
      _showOperationError();
    }
  }

  Future<void> _undoComplete(int eventId) async {
    try {
      await widget.controller.setCompleted(eventId, false);
    } catch (_) {
      _showOperationError();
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
      if (!mounted) {
        return;
      }
      setState(() => _expandedEventId = null);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已删除')));
    } catch (_) {
      _showOperationError();
    }
  }

  void _showOperationError() {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('操作失败，请重试')));
  }

  void _openDatabase() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => DatabasePage(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AtWill'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '菜单',
            onSelected: (value) {
              if (value == 'database') {
                _openDatabase();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'database',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgIcon('assets/icons/database.svg', size: 19),
                    SizedBox(width: 10),
                    Text('查看数据库'),
                  ],
                ),
              ),
            ],
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: SvgIcon(
                'assets/icons/menu.svg',
                size: 24,
                semanticLabel: '菜单',
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          if (widget.controller.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (widget.controller.loadError != null) {
            return _StateMessage(
              title: '无法读取事项',
              detail: '请检查数据文件权限后重试。',
              actionLabel: '重试',
              onAction: widget.controller.load,
            );
          }

          final events = widget.controller.incompleteEvents;
          if (events.isEmpty) {
            return const _StateMessage(title: '暂无未完成事项', detail: '点击下方加号添加事件');
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
                itemCount: events.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final event = events[index];
                  return _EventCard(
                    key: ValueKey(event.id),
                    event: event,
                    expanded: _expandedEventId == event.id,
                    onToggle: () {
                      setState(() {
                        _expandedEventId = _expandedEventId == event.id
                            ? null
                            : event.id;
                      });
                    },
                    onComplete: () => _completeEvent(event),
                    onEdit: () => _openEditDialog(event),
                    onDelete: () => _deleteEvent(event),
                  );
                },
              ),
            ),
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('add-event-button'),
        onPressed: _openAddDialog,
        tooltip: '添加事件',
        child: SvgIcon(
          'assets/icons/add.svg',
          size: 28,
          color: Theme.of(context).colorScheme.onPrimary,
          semanticLabel: '添加事件',
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    super.key,
    required this.event,
    required this.expanded,
    required this.onToggle,
    required this.onComplete,
    required this.onEdit,
    required this.onDelete,
  });

  final EventItem event;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onComplete;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final dateLabel = event.date.length == 10
        ? event.date.substring(5)
        : event.date;
    final timeLabel = event.startTime.isNotEmpty && event.endTime.isNotEmpty
        ? '${event.startTime}-${event.endTime}'
        : event.startTime.isNotEmpty
        ? event.startTime
        : event.endTime.isNotEmpty
        ? event.endTime
        : null;

    return AnimatedSize(
      duration: const Duration(milliseconds: 160),
      alignment: Alignment.topCenter,
      curve: Curves.easeOut,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      dateLabel,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (timeLabel != null)
                      Text(
                        timeLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: muted,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  event.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                if (event.details.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    event.details,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: muted,
                      height: 1.45,
                    ),
                  ),
                ],
                if (expanded) ...[
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 2,
                    runSpacing: 4,
                    children: [
                      _CardAction(
                        label: '已完成',
                        assetName: 'assets/icons/complete.svg',
                        onPressed: onComplete,
                      ),
                      _CardAction(
                        label: '编辑',
                        assetName: 'assets/icons/edit.svg',
                        onPressed: onEdit,
                      ),
                      _CardAction(
                        label: '删除',
                        assetName: 'assets/icons/delete.svg',
                        color: theme.colorScheme.error,
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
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
      style: TextButton.styleFrom(foregroundColor: effectiveColor),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgIcon(assetName, size: 17, color: effectiveColor),
          const SizedBox(width: 6),
          Text(label),
        ],
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.title,
    required this.detail,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
