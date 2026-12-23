import 'package:atwill_list/app.dart';
import 'package:atwill_list/data/event_database.dart';
import 'package:atwill_list/domain/event.dart';
import 'package:atwill_list/state/event_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late EventDatabase database;
  late EventController controller;

  setUp(() async {
    database = EventDatabase.inMemory();
    await database.initialize();
    controller = EventController(database);
    await controller.load();
  });

  tearDown(() {
    controller.dispose();
  });

  testWidgets('可新增事件、完成并撤销', (tester) async {
    await tester.pumpWidget(AtWillApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('AtWill'), findsOneWidget);
    expect(find.text('暂无未完成事项'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('add-event-button')));
    await tester.pumpAndSettle();
    expect(find.text('添加事件'), findsOneWidget);
    expect(find.text('可留空'), findsNothing);

    final dateField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('event-date-field')),
    );
    final startField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('event-start-field')),
    );
    final endField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('event-end-field')),
    );
    expect(dateField.controller!.text, isNotEmpty);
    expect(startField.controller!.text, isEmpty);
    expect(endField.controller!.text, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('event-start-field')),
      '08:00',
    );
    await tester.enterText(
      find.byKey(const ValueKey('event-end-field')),
      '09:00',
    );
    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      '测试事件',
    );
    await tester.enterText(
      find.byKey(const ValueKey('event-details-field')),
      '完整展示的详细内容',
    );
    await tester.tap(find.byKey(const ValueKey('event-save-button')));
    await tester.pumpAndSettle();

    expect(find.text('测试事件'), findsOneWidget);
    expect(find.text('完整展示的详细内容'), findsOneWidget);

    await tester.tap(find.text('测试事件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已完成'));
    await tester.pumpAndSettle();

    expect(find.text('测试事件'), findsNothing);
    expect(controller.events.single.completed, isTrue);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('测试事件'), findsOneWidget);
  });

  testWidgets('允许省略开始时间和结束时间', (tester) async {
    await tester.pumpWidget(AtWillApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('add-event-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      '无时间事项',
    );
    await tester.tap(find.byKey(const ValueKey('event-save-button')));
    await tester.pumpAndSettle();

    expect(find.text('无时间事项'), findsOneWidget);
    expect(controller.events.single.startTime, isEmpty);
    expect(controller.events.single.endTime, isEmpty);
  });

  testWidgets('完成提示在三秒后自动消失', (tester) async {
    await controller.addEvent(
      const EventDraft(
        date: '2026-12-23',
        startTime: '08:00',
        endTime: '09:00',
        title: '限时提示事项',
      ),
    );

    await tester.pumpWidget(AtWillApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('限时提示事项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已完成'));
    await tester.pumpAndSettle();

    expect(find.text('已标记为完成'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('已标记为完成'), findsNothing);
  });

  testWidgets('数据库页面展示全部记录并可恢复已完成项', (tester) async {
    await controller.addEvent(
      const EventDraft(
        date: '2026-12-23',
        startTime: '08:00',
        endTime: '09:00',
        title: '待处理事项',
      ),
    );
    await controller.addEvent(
      const EventDraft(
        date: '2026-12-24',
        startTime: '10:00',
        endTime: '11:00',
        title: '已完成事项',
      ),
    );
    final completedEvent = controller.events.last;
    await controller.setCompleted(completedEvent.id, true);

    await tester.pumpWidget(AtWillApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看数据库'));
    await tester.pumpAndSettle();

    expect(find.text('数据库'), findsOneWidget);
    expect(find.text('待处理事项'), findsOneWidget);
    expect(find.text('已完成事项'), findsOneWidget);
    expect(find.text('恢复'), findsOneWidget);

    await tester.ensureVisible(find.text('恢复'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();
    expect(find.text('已完成事项'), findsOneWidget);
    expect(find.text('恢复'), findsNothing);
    expect(controller.incompleteEvents, hasLength(2));
  });
}
