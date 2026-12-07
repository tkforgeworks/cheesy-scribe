import '../db/app_database.dart';
import '../models/models.dart';

/// [AppSettings] persisted as key/value rows (keys = `toJson` keys,
/// values as text).
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Stream<AppSettings> watch() =>
      _db.select(_db.settings).watch().map(_fromRows);

  Future<AppSettings> load() async =>
      _fromRows(await _db.select(_db.settings).get());

  /// Writes every key; keys absent from [settings] (a cleared display
  /// name) are removed so the defaults apply again.
  Future<void> save(AppSettings settings) =>
      _db.transaction(() => _write(settings));

  /// Reads, changes and writes in one transaction, so two updates that
  /// overlap (the tour closing while sync stamps memberSince) both land:
  /// drift runs transactions one at a time, and each one reads what the
  /// previous one wrote (CHEESE-83).
  Future<void> update(AppSettings Function(AppSettings) change) =>
      _db.transaction(() async => _write(change(await load())));

  Future<void> _write(AppSettings settings) async {
    final json = settings.toJson();
    await _db.delete(_db.settings).go();
    for (final e in json.entries) {
      await _db
          .into(_db.settings)
          .insert(SettingsCompanion.insert(key: e.key, value: '${e.value}'));
    }
  }

  static AppSettings _fromRows(List<SettingRow> rows) =>
      AppSettings.fromJson({for (final r in rows) r.key: r.value});
}
