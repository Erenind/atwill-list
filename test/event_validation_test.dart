import 'package:atwill_list/domain/event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EventValidator', () {
    test('接受合法的同一天事件', () {
      const draft = EventDraft(
        date: '2026-12-23',
        startTime: '08:30',
        endTime: '09:45',
        title: '阅读设计稿',
        details: '完成 Linux 版',
      );

      expect(EventValidator.validateDraft(draft), isEmpty);
      expect(EventValidator.parseDate('2024-02-29'), DateTime(2024, 2, 29));
      expect(EventValidator.parseTimeToMinutes('23:59'), 1439);
    });

    test('拒绝无效日期、无效时间和不存在的日期', () {
      const draft = EventDraft(
        date: '2026-02-30',
        startTime: '24:00',
        endTime: '08:00',
        title: '   ',
      );

      final errors = EventValidator.validateDraft(draft);
      expect(errors, contains('日期格式应为 yyyy-mm-dd'));
      expect(errors, contains('开始时间格式应为 hh:mm'));
      expect(errors, contains('请填写标题'));

      final invalidEndErrors = EventValidator.validateDraft(
        const EventDraft(
          date: '2026-12-23',
          startTime: '',
          endTime: '9:00',
          title: '无效结束时间',
        ),
      );
      expect(invalidEndErrors, contains('结束时间格式应为 hh:mm'));
    });

    test('结束时间必须严格晚于开始时间', () {
      expect(EventValidator.validateEndTime('09:00', '09:00'), '结束时间必须晚于开始时间');
      expect(EventValidator.validateEndTime('10:00', '09:00'), '结束时间必须晚于开始时间');
      expect(EventValidator.validateEndTime('09:00', '09:01'), isNull);
    });

    test('开始时间和结束时间均可独立省略', () {
      const noTimes = EventDraft(
        date: '2026-12-23',
        startTime: '',
        endTime: '',
        title: '全天事项',
      );
      const onlyStart = EventDraft(
        date: '2026-12-23',
        startTime: '08:00',
        endTime: '',
        title: '只有开始时间',
      );
      const onlyEnd = EventDraft(
        date: '2026-12-23',
        startTime: '',
        endTime: '09:00',
        title: '只有结束时间',
      );

      expect(EventValidator.validateDraft(noTimes), isEmpty);
      expect(EventValidator.validateDraft(onlyStart), isEmpty);
      expect(EventValidator.validateDraft(onlyEnd), isEmpty);
    });
  });
}
