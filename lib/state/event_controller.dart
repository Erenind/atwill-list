import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/event_store.dart';
import '../domain/event.dart';

class EventController extends ChangeNotifier {
  EventController(this._store);

  final EventStore _store;

  List<EventItem> _events = const [];
  bool _isLoading = true;
  Object? _loadError;

  List<EventItem> get events => List.unmodifiable(_events);

  List<EventItem> get incompleteEvents {
    return _events.where((event) => !event.completed).toList(growable: false);
  }

  bool get isLoading => _isLoading;

  Object? get loadError => _loadError;

  Future<void> load() async {
    _isLoading = true;
    _loadError = null;
    notifyListeners();

    try {
      _events = await _store.getAll();
    } catch (error) {
      _loadError = error;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addEvent(EventDraft draft) async {
    _ensureValid(draft);
    await _store.insert(draft);
    await _reload();
  }

  Future<void> addEvents(List<EventDraft> drafts) async {
    for (final draft in drafts) {
      _ensureValid(draft);
    }
    await _store.insertMany(drafts);
    await _reload();
  }

  Future<void> updateEvent(int id, EventDraft draft) async {
    _ensureValid(draft);
    await _store.update(id, draft);
    await _reload();
  }

  Future<void> setCompleted(int id, bool completed) async {
    await _store.setCompleted(id, completed);
    await _reload();
  }

  Future<void> deleteEvent(int id) async {
    await _store.delete(id);
    await _reload();
  }

  void _ensureValid(EventDraft draft) {
    final errors = EventValidator.validateDraft(draft);
    if (errors.isNotEmpty) {
      throw ArgumentError(errors.join('\n'));
    }
  }

  Future<void> _reload() async {
    _events = await _store.getAll();
    _loadError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_store.close());
    super.dispose();
  }
}
