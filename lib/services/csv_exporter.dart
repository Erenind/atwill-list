import 'dart:convert';

import '../domain/event.dart';

abstract final class CsvExporter {
  static const List<String> headers = ['日期', '开始时间', '结束时间', '标题', '详细', '已完成'];

  static String build(List<EventItem> events) {
    final rows = <String>[headers.map(_escape).join(',')];
    for (final event in events) {
      rows.add(
        [
          event.date,
          event.startTime,
          event.endTime,
          event.title,
          event.details,
          event.completed ? '是' : '否',
        ].map(_escape).join(','),
      );
    }
    return '${rows.join('\r\n')}\r\n';
  }

  static List<int> buildBytes(List<EventItem> events) {
    return [0xEF, 0xBB, 0xBF, ...utf8.encode(build(events))];
  }

  static String suggestedFileName(DateTime now) {
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${twoDigits(now.month)}${twoDigits(now.day)}'
        '-${twoDigits(now.hour)}${twoDigits(now.minute)}';
    return 'atwill-list-$stamp.csv';
  }

  static String _escape(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
