import 'package:atwill_list/data/event_database.dart';
import 'package:atwill_list/domain/event.dart';
import 'package:atwill_list/state/event_controller.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('完成事件后从主页列表隐藏，恢复后重新出现', () async {
    await controller.addEvent(
      const EventDraft(
        date: '2026-12-23',
        startTime: '08:00',
        endTime: '09:00',
        title: '待处理事项',
      ),
    );
    final event = controller.events.single;
    expect(controller.incompleteEvents, hasLength(1));

    await controller.setCompleted(event.id, true);
    expect(controller.incompleteEvents, isEmpty);
    expect(controller.events.single.completed, isTrue);

    await controller.setCompleted(event.id, false);
    expect(controller.incompleteEvents.single.title, '待处理事项');
  });

  test('控制器拒绝不合法的草稿', () async {
    const invalidDraft = EventDraft(
      date: '2026-12-23',
      startTime: '10:00',
      endTime: '09:00',
      title: '无效事件',
    );

    await expectLater(controller.addEvent(invalidDraft), throwsArgumentError);
    expect(controller.events, isEmpty);
  });

  test('一次性添加多条事件并保持时间排序', () async {
    await controller.addEvents(const [
      EventDraft(
        date: '2026-12-25',
        startTime: '15:00',
        endTime: '16:00',
        title: '下午事项',
      ),
      EventDraft(
        date: '2026-12-25',
        startTime: '09:00',
        endTime: '',
        title: '上午事项',
      ),
    ]);

    expect(controller.events, hasLength(2));
    expect(controller.events.map((event) => event.title), ['上午事项', '下午事项']);
    expect(controller.events.every((event) => !event.completed), isTrue);
  });

  test('批量添加前校验全部事件，失败时不写入任何一条', () async {
    await expectLater(
      controller.addEvents(const [
        EventDraft(
          date: '2026-12-25',
          startTime: '09:00',
          endTime: '10:00',
          title: '合法事项',
        ),
        EventDraft(
          date: '2026-12-25',
          startTime: '10:00',
          endTime: '09:00',
          title: '无效事项',
        ),
      ]),
      throwsArgumentError,
    );

    expect(controller.events, isEmpty);
  });
}
