import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../domain/event.dart';
import 'event_store.dart';

class EventDatabase implements EventStore {
  EventDatabase._(this._database);

  factory EventDatabase.open(String filePath) {
    final file = File(filePath);
    file.parent.createSync(recursive: true);
    return EventDatabase._(sqlite3.open(file.path));
  }

  factory EventDatabase.inMemory() {
    return EventDatabase._(sqlite3.openInMemory());
  }

  final Database _database;
  bool _closed = false;

  @override
  Future<void> initialize() async {
    _database.execute('PRAGMA journal_mode = WAL;');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        title TEXT NOT NULL,
        details TEXT NOT NULL DEFAULT '',
        completed INTEGER NOT NULL DEFAULT 0 CHECK (completed IN (0, 1))
      );
    ''');
    _database.execute(
      'CREATE INDEX IF NOT EXISTS events_time_idx '
      'ON events (date, start_time, id);',
    );
  }

  @override
  Future<List<EventItem>> getAll() async {
    final rows = _database.select('''
      SELECT id, date, start_time, end_time, title, details, completed
      FROM events
      ORDER BY date ASC, start_time ASC, id ASC;
    ''');

    return rows
        .map(
          (row) => EventItem(
            id: row['id'] as int,
            date: row['date'] as String,
            startTime: row['start_time'] as String,
            endTime: row['end_time'] as String,
            title: row['title'] as String,
            details: row['details'] as String,
            completed: (row['completed'] as int) == 1,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<int> insert(EventDraft draft) async {
    _insert(draft);
    return _database.lastInsertRowId;
  }

  @override
  Future<void> insertMany(List<EventDraft> drafts) async {
    if (drafts.isEmpty) {
      return;
    }
    _database.execute('BEGIN IMMEDIATE;');
    try {
      for (final draft in drafts) {
        _insert(draft);
      }
      _database.execute('COMMIT;');
    } catch (_) {
      _database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _insert(EventDraft draft) {
    _database.execute(
      '''
      INSERT INTO events
        (date, start_time, end_time, title, details, completed)
      VALUES (?, ?, ?, ?, ?, 0);
      ''',
      [
        draft.date,
        draft.startTime,
        draft.endTime,
        draft.title.trim(),
        draft.details,
      ],
    );
  }

  @override
  Future<void> update(int id, EventDraft draft) async {
    _database.execute(
      '''
      UPDATE events
      SET date = ?, start_time = ?, end_time = ?, title = ?, details = ?
      WHERE id = ?;
      ''',
      [
        draft.date,
        draft.startTime,
        draft.endTime,
        draft.title.trim(),
        draft.details,
        id,
      ],
    );
  }

  @override
  Future<void> setCompleted(int id, bool completed) async {
    _database.execute('UPDATE events SET completed = ? WHERE id = ?;', [
      completed ? 1 : 0,
      id,
    ]);
  }

  @override
  Future<void> delete(int id) async {
    _database.execute('DELETE FROM events WHERE id = ?;', [id]);
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    _database.close();
  }
}
