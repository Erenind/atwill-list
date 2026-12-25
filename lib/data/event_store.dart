import '../domain/event.dart';

abstract interface class EventStore {
  Future<void> initialize();

  Future<List<EventItem>> getAll();

  Future<int> insert(EventDraft draft);

  Future<void> insertMany(List<EventDraft> drafts);

  Future<void> update(int id, EventDraft draft);

  Future<void> setCompleted(int id, bool completed);

  Future<void> delete(int id);

  Future<void> close();
}
