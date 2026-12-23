import 'dart:io';

import 'package:atwill_list/data/event_database.dart';
import 'package:atwill_list/domain/event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('关闭并重新打开数据库文件后记录仍然存在', () async {
    final directory = await Directory.systemTemp.createTemp(
      'atwill-list-db-test.',
    );
    addTearDown(() => directory.delete(recursive: true));
    final databasePath = '${directory.path}/atwill_list.sqlite';

    final first = EventDatabase.open(databasePath);
    await first.initialize();
    await first.insert(
      const EventDraft(
        date: '2026-12-23',
        startTime: '08:00',
        endTime: '09:00',
        title: '持久化测试',
        details: '关闭数据库后重新读取',
      ),
    );
    await first.close();

    final reopened = EventDatabase.open(databasePath);
    await reopened.initialize();
    final events = await reopened.getAll();
    expect(events, hasLength(1));
    expect(events.single.title, '持久化测试');
    expect(events.single.details, '关闭数据库后重新读取');
    await reopened.close();
  });
}
