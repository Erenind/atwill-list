class EventDraft {
  const EventDraft({
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.title,
    this.details = '',
  });

  final String date;
  final String startTime;
  final String endTime;
  final String title;
  final String details;
}

class EventItem {
  const EventItem({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.title,
    required this.details,
    required this.completed,
  });

  final int id;
  final String date;
  final String startTime;
  final String endTime;
  final String title;
  final String details;
  final bool completed;

  EventDraft toDraft() {
    return EventDraft(
      date: date,
      startTime: startTime,
      endTime: endTime,
      title: title,
      details: details,
    );
  }
}

abstract final class EventValidator {
  static final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _timePattern = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

  static DateTime? parseDate(String value) {
    final match = _datePattern.firstMatch(value);
    if (match == null) {
      return null;
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  static int? parseTimeToMinutes(String value) {
    final match = _timePattern.firstMatch(value);
    if (match == null) {
      return null;
    }
    return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
  }

  static String? validateDate(String? value) {
    if (value == null || value.isEmpty) {
      return '请选择日期';
    }
    if (parseDate(value) == null) {
      return '日期格式应为 yyyy-mm-dd';
    }
    return null;
  }

  static String? validateTime(String? value, {required String label}) {
    if (value == null || value.isEmpty) {
      return null;
    }
    if (parseTimeToMinutes(value) == null) {
      return '$label格式应为 hh:mm';
    }
    return null;
  }

  static String? validateEndTime(String? start, String? end) {
    final startMinutes = start == null || start.isEmpty
        ? null
        : parseTimeToMinutes(start);
    final endMinutes = end == null || end.isEmpty
        ? null
        : parseTimeToMinutes(end);

    if (startMinutes == null || endMinutes == null) {
      return null;
    }
    if (endMinutes <= startMinutes) {
      return '结束时间必须晚于开始时间';
    }
    return null;
  }

  static String? validateTitle(String? value) {
    if (value == null || value.trim().isEmpty) {
      return '请填写标题';
    }
    return null;
  }

  static List<String> validateDraft(EventDraft draft) {
    final errors = <String>[];
    final dateError = validateDate(draft.date);
    final startError = validateTime(draft.startTime, label: '开始时间');
    final endFormatError = validateTime(draft.endTime, label: '结束时间');
    final rangeError = validateEndTime(draft.startTime, draft.endTime);
    final titleError = validateTitle(draft.title);

    if (dateError != null) {
      errors.add(dateError);
    }
    if (startError != null) {
      errors.add(startError);
    }
    if (endFormatError != null) {
      errors.add(endFormatError);
    }
    if (rangeError != null) {
      errors.add(rangeError);
    }
    if (titleError != null) {
      errors.add(titleError);
    }
    return errors;
  }
}
