import 'package:atwill_list/data/event_database.dart';
import 'package:atwill_list/domain/event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late EventDatabase database;

  setUp(() async {
    database = EventDatabase.inMemory();
    await database.initialize();
  });

  tearDown(() async {
    await database.close();
  });

  test('插入、排序、编辑、完成和删除均持久化到当前数据库', () async {
    final laterId = await database.insert(
      const EventDraft(
        date: '2026-12-24',
        startTime: '10:00',
        endTime: '11:00',
        title: '  后排事件  ',
        details: '详细内容',
      ),
    );
    final earlierId = await database.insert(
      const EventDraft(
        date: '2026-12-23',
        startTime: '18:00',
        endTime: '19:00',
        title: '晚间事件',
      ),
    );

    var events = await database.getAll();
    expect(events.map((event) => event.id), [earlierId, laterId]);
    expect(events.last.title, '后排事件');

    await database.update(
      laterId,
      const EventDraft(
        date: '2026-12-24',
        startTime: '10:00',
        endTime: '11:30',
        title: '更新后的标题',
        details: '新的详细内容',
      ),
    );
    await database.setCompleted(laterId, true);

    events = await database.getAll();
    expect(events.last.title, '更新后的标题');
    expect(events.last.endTime, '11:30');
    expect(events.last.completed, isTrue);

    await database.setCompleted(laterId, false);
    events = await database.getAll();
    expect(events.last.completed, isFalse);

    await database.delete(earlierId);
    events = await database.getAll();
    expect(events.map((event) => event.id), [laterId]);
  });
}
