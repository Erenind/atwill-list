import 'dart:convert';

import 'package:atwill_list/domain/event.dart';
import 'package:atwill_list/services/csv_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('生成带中文表头、状态和标准转义的 UTF-8 BOM CSV', () {
    const event = EventItem(
      id: 1,
      date: '2026-12-23',
      startTime: '08:30',
      endTime: '09:45',
      title: '买, "牛奶"',
      details: '第一行\n第二行',
      completed: true,
    );

    final csv = CsvExporter.build([event]);
    expect(
      csv,
      '日期,开始时间,结束时间,标题,详细,已完成\r\n'
      '2026-12-23,08:30,09:45,"买, ""牛奶""","第一行\n第二行",是\r\n',
    );

    final bytes = CsvExporter.buildBytes([event]);
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(bytes.skip(3).toList()), csv);
  });

  test('按本地时间生成 CSV 文件名', () {
    expect(
      CsvExporter.suggestedFileName(DateTime(2026, 2, 3, 4, 5)),
      'atwill-list-20260203-0405.csv',
    );
  });
}
