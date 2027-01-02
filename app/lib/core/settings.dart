/// User settings that are not domain data.
///
/// Just the backend address for now. Deliberately *not* in the wardrobe
/// database: it is configuration, it has no history worth keeping, and mixing
/// it into the item store would mean a schema migration to change a URL.
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import 'look.dart';
import 'theme.dart';

/// Where the scan backend lives.
///
/// A physical device cannot reach the developer's `localhost`, so this is
/// editable in the app rather than baked in at build time — which also means a
/// tester can be handed a build and pointed at a server without a rebuild.
///
/// A build can still be given a better starting point than `localhost`, with
/// `--dart-define=BACKEND_URL=https://…`. It is only that, a starting point: an
/// address somebody has saved always wins over it.
const defaultBackendUrl = builtInBackendUrl == ''
    ? fallbackBackendUrl
    : builtInBackendUrl;

/// The address this build was given, or empty when it was given none.
const builtInBackendUrl = String.fromEnvironment('BACKEND_URL');

/// What is tried when nobody has said anything: a server on this same machine,
/// which is right for somebody developing and wrong for everybody else.
const fallbackBackendUrl = 'http://localhost:8000';

class SettingsStore {
  SettingsStore(this._prefs);

  static const _backendUrlKey = 'backendUrl';
  static const _washerKey = 'washerBrand';
  static const _dryerKey = 'dryerBrand';
  static const _customWasherKey = 'customWasherProfile';
  static const _customDryerKey = 'customDryerProfile';
  static const _splitDryingKey = 'splitDrying';
  static const _separateWashingKey = 'separateWashing';
  static const _syncTokenKey = 'syncToken';
  static const _syncCursorKey = 'syncCursorRemote';
  static const _syncLocalCursorKey = 'syncCursorLocal';
  static const _photoIndexKey = 'syncPhotoIndex';
  static const _syncServerKey = 'syncServer';
  static const _nudgeMinutesKey = 'eveningNudgeMinutes';
  static const _appearanceKey = 'appearance';
  static const _lookKey = 'look';
  static const _weekPlanKey = 'weekPlan';
  static const _washTimersKey = 'washTimers';
  static const _savedFiltersKey = 'savedFilters';
  static const _nudgesSnoozedKey = 'washNudgesSnoozed';
  static const _washReminderKey = 'washReminder';
  static const _lastBackupKey = 'lastBackupAt';
  static const _lastBackupGarmentsKey = 'garmentsAtLastBackup';
  static const _backupCardSnoozedKey = 'backupCardSnoozedUntil';
  static const _swapCardSnoozedKey = 'swapCardSnoozedUntil';
  static const _autoSyncKey = 'autoSync';
  static const _welcomedKey = 'welcomed';
  static const _recutOfferClosedKey = 'recutOfferClosed.board';

  final SharedPreferences _prefs;

  String get backendUrl =>
      _prefs.getString(_backendUrlKey) ?? defaultBackendUrl;

  /// Whether somebody chose the address, rather than it being the default.
  bool get hasSavedBackendUrl => _prefs.containsKey(_backendUrlKey);

  /// Saves the address. An empty one takes the choice back, so that a later
  /// build's own default is free to apply.
  Future<void> setBackendUrl(String value) {
    final trimmed = value.trim();
    return _write(_backendUrlKey, trimmed.isEmpty ? null : trimmed);
  }

  /// Whether a linked device syncs by itself. On until switched off, and
  /// without effect until the device is linked.
  bool get autoSync => _prefs.getBool(_autoSyncKey) ?? true;

  Future<void> setAutoSync(bool value) => _prefs.setBool(_autoSyncKey, value);

  /// Whether the first-run welcome has been seen, or was never needed.
  bool get welcomed => _prefs.getBool(_welcomedKey) ?? false;

  Future<void> setWelcomed() => _prefs.setBool(_welcomedKey, true);

  /// Whether a load may be split into more than one drying group.
  ///
  /// Off by default, which is what the app has always done: the load dries as
  /// one, at the most restrictive spec any member demands. Safe, and wasteful
  /// — one air-dry-only garment sends the whole drum to the airer.
  bool get splitDrying => _prefs.getBool(_splitDryingKey) ?? false;

  Future<void> setSplitDrying(bool value) =>
      _prefs.setBool(_splitDryingKey, value);

  /// Whether colours that could share a drum are kept in their own loads.
  ///
  /// Off by default: the sorter combines whatever it has judged safe to
  /// combine, which is fewer, fuller loads. On, each colour class washes on
  /// its own — more loads, more water, and the answer somebody wants when
  /// they have been burnt by a dye run and no longer care what the rules say
  /// is safe.
  ///
  /// Never the other direction. This can only separate loads the sorter would
  /// have combined; it cannot combine ones the sorter separated, because
  /// those were separated to stop a white shirt coming out pink.
  bool get separateWashing => _prefs.getBool(_separateWashingKey) ?? false;

  Future<void> setSeparateWashing(bool value) =>
      _prefs.setBool(_separateWashingKey, value);

  /// The chosen machines, by catalogue key.
  ///
  /// Stored as a key rather than a serialised profile so a corrected or
  /// expanded catalogue reaches existing users. The profiles are brand
  /// archetypes that will be refined; freezing a copy into preferences would
  /// mean every improvement only ever applied to new installs.
  String? get washerBrand => _readBrand(_washerKey, seededWashers);

  String? get dryerBrand => _readBrand(_dryerKey, seededDryers);

  Future<void> setWasherBrand(String? brand) => _write(_washerKey, brand);

  Future<void> setDryerBrand(String? brand) => _write(_dryerKey, brand);

  /// A machine AI identified from its exact brand and model, if one was ever
  /// built.
  ///
  /// The opposite kind of storage from [washerBrand]: that is a lookup key
  /// into a catalogue that keeps improving, so a fresh copy is read from it
  /// every time. This *is* a frozen copy — the entire point of asking AI for
  /// one exact machine's programme list is to keep the answer for that
  /// machine, not to look anything up again. A corrupted or outdated record
  /// is read as absent rather than thrown, the same reasoning `ImageStore`
  /// already applies to a photo that no longer decodes: a wardrobe that
  /// crashes on a bad cache entry is worse than one that quietly falls back.
  WasherProfile? get customWasher =>
      _readProfile(_customWasherKey, WasherProfile.fromJson);

  DryerProfile? get customDryer =>
      _readProfile(_customDryerKey, DryerProfile.fromJson);

  Future<void> setCustomWasher(WasherProfile? profile) =>
      _writeProfile(_customWasherKey, profile?.toJson());

  Future<void> setCustomDryer(DryerProfile? profile) =>
      _writeProfile(_customDryerKey, profile?.toJson());

  /// When the evening reminder fires, as minutes after midnight, or null when
  /// it is off.
  ///
  /// Minutes rather than a serialised time, so the value is one integer that
  /// cannot be half-written, and null rather than a separate "enabled" flag,
  /// so on and off cannot disagree with each other.
  int? get nudgeMinutes {
    final stored = _prefs.getInt(_nudgeMinutesKey);
    return stored != null && stored >= 0 && stored < 24 * 60 ? stored : null;
  }

  Future<void> setNudgeMinutes(int? minutes) async {
    if (minutes == null) {
      await _prefs.remove(_nudgeMinutesKey);
    } else {
      await _prefs.setInt(_nudgeMinutesKey, minutes);
    }
  }

  /// How the app is dressed. [Appearance.system] until somebody chooses.
  ///
  /// Stored as the enum's name and not its index: an index is a fact about the
  /// order this build happens to declare the values in, and adding one in the
  /// middle later would quietly re-label everybody's choice. A name this build
  /// does not know — written by a newer one, or by hand — reads as the default,
  /// which is what the app did before there was a choice. The colour of a
  /// screen is not worth a crash at startup.
  ///
  /// The web shell reads this same key straight out of local storage before
  /// Flutter has started, to paint the right colour in the first moment; see
  /// `web/index.html`, and the test that keeps the two in step.
  Appearance get appearance => switch (_prefs.get(_appearanceKey)) {
    final String name =>
      Appearance.values.asNameMap()[name] ?? Appearance.system,
    _ => Appearance.system,
  };

  Future<void> setAppearance(Appearance value) =>
      _prefs.setString(_appearanceKey, value.name);

  /// Colour, corners, sizes and layout. The default until somebody chooses, and
  /// for anything stored that does not read.
  Look get look => _readProfile(_lookKey, Look.fromJson) ?? const Look();

  Future<void> setLook(Look value) => _writeProfile(
    _lookKey,
    // Nothing chosen is nothing stored, so that a backup made now does not
    // carry the defaults over somebody's choices on another phone.
    value == const Look() ? null : value.toJson(),
  );

  /// The outfits put on days still to come.
  WeekPlan get weekPlan =>
      _readProfile(_weekPlanKey, WeekPlan.fromJson) ?? const WeekPlan();

  Future<void> setWeekPlan(WeekPlan plan) =>
      _writeProfile(_weekPlanKey, plan.isEmpty ? null : plan.toJson());

  /// Searches kept under a name.
  List<SavedFilter> get savedFilters =>
      _savedFilters(_prefs.getString(_savedFiltersKey));

  static List<SavedFilter> _savedFilters(String? stored) {
    if (stored == null) return const [];
    try {
      return [
        for (final entry in jsonDecode(stored) as List<Object?>)
          ?SavedFilter.tryFromJson(entry),
      ];
    } on FormatException {
      return const [];
    } on TypeError {
      return const [];
    }
  }

  Future<void> setSavedFilters(List<SavedFilter> filters) => _write(
    _savedFiltersKey,
    filters.isEmpty
        ? null
        : jsonEncode([for (final filter in filters) filter.toJson()]),
  );

  /// The wash nudges put away with "Not now", and until when, by their key.
  Map<String, DateTime> get washNudgesSnoozed {
    final stored = _prefs.getString(_nudgesSnoozedKey);
    if (stored == null) return const {};
    try {
      return {
        for (final MapEntry(:key, :value)
            in (jsonDecode(stored) as Map<String, Object?>).entries)
          key: ?DateTime.tryParse('$value'),
      };
    } on FormatException {
      return const {};
    } on TypeError {
      return const {};
    }
  }

  Future<void> setWashNudgesSnoozed(Map<String, DateTime> until) => _write(
    _nudgesSnoozedKey,
    until.isEmpty
        ? null
        : jsonEncode({
            for (final MapEntry(:key, :value) in until.entries)
              key: value.toUtc().toIso8601String(),
          }),
  );

  /// The washes that are running. Not in a backup: by the time one is restored
  /// they are over.
  List<WashTimer> get washTimers {
    final stored = _prefs.getString(_washTimersKey);
    if (stored == null) return const [];
    try {
      return [
        for (final entry in jsonDecode(stored) as List<Object?>)
          ?WashTimer.tryFromJson(entry),
      ];
    } on FormatException {
      return const [];
    } on TypeError {
      return const [];
    }
  }

  Future<void> setWashTimers(List<WashTimer> timers) => _write(
    _washTimersKey,
    timers.isEmpty
        ? null
        : jsonEncode([for (final timer in timers) timer.toJson()]),
  );

  /// Whether to be told when a wash is done, on a phone that can.
  bool get washReminder => _prefs.getBool(_washReminderKey) ?? true;

  Future<void> setWashReminder(bool on) => _prefs.setBool(_washReminderKey, on);

  /// When the last backup was made, or null if there never was one.
  ///
  /// Recorded when the file was handed over, not when somebody later restored
  /// from one: a restore says nothing about whether *this* wardrobe is safe.
  DateTime? get lastBackupAt => _readTime(_lastBackupKey);

  /// How many garments the wardrobe held at the last backup, so "it has grown
  /// since" can be answered without opening the file.
  int? get garmentsAtLastBackup => _prefs.getInt(_lastBackupGarmentsKey);

  Future<void> setLastBackup(DateTime at, {required int garments}) async {
    await _prefs.setString(_lastBackupKey, at.toUtc().toIso8601String());
    await _prefs.setInt(_lastBackupGarmentsKey, garments);
  }

  /// Until when "Later" has put the Wardrobe's backup card away.
  DateTime? get backupCardSnoozedUntil => _readTime(_backupCardSnoozedKey);

  Future<void> setBackupCardSnoozedUntil(DateTime until) =>
      _prefs.setString(_backupCardSnoozedKey, until.toUtc().toIso8601String());

  /// Until when "Not now" has put the Wardrobe's seasonal-swap card away.
  DateTime? get swapCardSnoozedUntil => _readTime(_swapCardSnoozedKey);

  Future<void> setSwapCardSnoozedUntil(DateTime until) =>
      _prefs.setString(_swapCardSnoozedKey, until.toUtc().toIso8601String());

  /// Whether the Wardrobe's offer to re-cut old pictures has been answered,
  /// by doing it or by "No thanks".
  bool get recutOfferClosed => _prefs.getBool(_recutOfferClosedKey) ?? false;

  Future<void> setRecutOfferClosed() =>
      _prefs.setBool(_recutOfferClosedKey, true);

  /// The preferences a backup carries to another phone, as plain JSON.
  ///
  /// **What is deliberately not here**, and why:
  ///
  /// * the sync token: it is the key to a synced wardrobe, and a backup is a
  ///   file people email to themselves and leave in downloads folders;
  /// * the server address: it describes where *this* phone can reach a server
  ///   (usually `localhost` in development), so on another it is wrong more
  ///   often than right;
  /// * the sync cursors: they describe one account on one device;
  /// * the evening reminder: it only works once this phone has been given
  ///   permission, and restoring a switch that says "on" over a phone that
  ///   will never fire it is worse than leaving it off.
  ///
  /// Only what has been chosen is included; a preference nobody changed is
  /// left out so that restoring it cannot overwrite a choice made since.
  Map<String, Object?> portableSettings() {
    final out = <String, Object?>{};
    if (washerBrand case final String brand) out[_washerKey] = brand;
    if (dryerBrand case final String brand) out[_dryerKey] = brand;
    if (customWasher case final WasherProfile profile) {
      out[_customWasherKey] = profile.toJson();
    }
    if (customDryer case final DryerProfile profile) {
      out[_customDryerKey] = profile.toJson();
    }
    for (final key in [_splitDryingKey, _separateWashingKey]) {
      if (_prefs.getBool(key) case final bool value) out[key] = value;
    }
    if (_prefs.get(_appearanceKey) is String) {
      out[_appearanceKey] = appearance.name;
    }
    if (_prefs.containsKey(_lookKey)) out[_lookKey] = look.toJson();
    if (!weekPlan.isEmpty) out[_weekPlanKey] = weekPlan.toJson();
    if (savedFilters.isNotEmpty) {
      out[_savedFiltersKey] = [
        for (final filter in savedFilters) filter.toJson(),
      ];
    }
    return out;
  }

  /// Applies preferences read from a backup, and says how many were set.
  ///
  /// With [overwrite] false a preference this phone already has is kept: a
  /// merge adds what is missing. Anything that does not read as a valid value
  /// for its key is skipped, as the getters above skip it — a backup is not a
  /// place to learn that a catalogue entry has since been renamed.
  Future<int> applyPortableSettings(
    Map<String, Object?> settings, {
    required bool overwrite,
  }) async {
    var applied = 0;

    bool wanted(String key) => overwrite || !_prefs.containsKey(key);

    Future<void> string(
      String key,
      Object? value,
      bool Function(String) ok,
    ) async {
      if (value is String && ok(value) && wanted(key)) {
        await _prefs.setString(key, value);
        applied++;
      }
    }

    Future<void> profile(
      String key,
      Object? value,
      Object Function(Map<String, Object?>) read,
    ) async {
      if (value is! Map<String, Object?> || !wanted(key)) return;
      try {
        read(value);
      } on Object {
        return;
      }
      await _prefs.setString(key, jsonEncode(value));
      applied++;
    }

    await string(_washerKey, settings[_washerKey], seededWashers.containsKey);
    await string(_dryerKey, settings[_dryerKey], seededDryers.containsKey);
    await profile(
      _customWasherKey,
      settings[_customWasherKey],
      WasherProfile.fromJson,
    );
    await profile(
      _customDryerKey,
      settings[_customDryerKey],
      DryerProfile.fromJson,
    );
    for (final key in [_splitDryingKey, _separateWashingKey]) {
      if (settings[key] case final bool value when wanted(key)) {
        await _prefs.setBool(key, value);
        applied++;
      }
    }
    await string(
      _appearanceKey,
      settings[_appearanceKey],
      Appearance.values.asNameMap().containsKey,
    );
    await profile(_lookKey, settings[_lookKey], Look.fromJson);
    await profile(_weekPlanKey, settings[_weekPlanKey], WeekPlan.fromJson);
    if (settings[_savedFiltersKey] case final List<Object?> filters
        when wanted(_savedFiltersKey) &&
            _savedFilters(jsonEncode(filters)).isNotEmpty) {
      await _prefs.setString(_savedFiltersKey, jsonEncode(filters));
      applied++;
    }
    return applied;
  }

  // --- Weather. One block, so it merges as one hunk. Values are decoded by
  // the weather feature; the store only keeps the strings.
  static const _weatherOnKey = 'weatherOn';
  static const _weatherPlaceKey = 'weatherPlace';
  static const _weatherUnitKey = 'weatherUnit';
  static const _weatherCacheKey = 'weatherLastGood';

  /// On unless switched off; with no place set it does nothing either way.
  bool get weatherOn => _prefs.getBool(_weatherOnKey) ?? true;
  Future<void> setWeatherOn(bool value) => _prefs.setBool(_weatherOnKey, value);

  /// JSON of the chosen place, or null.
  String? get weatherPlaceJson => _prefs.getString(_weatherPlaceKey);
  Future<void> setWeatherPlaceJson(String? json) =>
      _write(_weatherPlaceKey, json);

  /// `celsius` or `fahrenheit`, or null to follow the device locale.
  String? get weatherUnitName => _prefs.getString(_weatherUnitKey);
  Future<void> setWeatherUnitName(String? name) =>
      _write(_weatherUnitKey, name);

  /// The last forecast that was fetched successfully, as JSON.
  String? get weatherLastGoodJson => _prefs.getString(_weatherCacheKey);
  Future<void> setWeatherLastGoodJson(String? json) =>
      _write(_weatherCacheKey, json);

  /// The sync credential, or null when sync has not been set up.
  ///
  /// A bearer token: whoever holds it owns the wardrobe on the server. Kept in
  /// the same preferences as everything else, which is honest about the level
  /// of protection — this is not a secure enclave, and pretending otherwise by
  /// hiding it somewhere marginally less obvious would be worse than saying so.
  String? get syncToken {
    final stored = _prefs.getString(_syncTokenKey)?.trim();
    return stored == null || stored.isEmpty ? null : stored;
  }

  Future<void> setSyncToken(String? value) {
    final trimmed = value?.trim() ?? '';
    return _write(_syncTokenKey, trimmed.isEmpty ? null : trimmed);
  }

  /// The two sync cursors, persisted so a restart does not re-pull everything.
  ///
  /// Two rather than one because they are in different clocks — see the note
  /// on `SyncCursor` in the core. Storing them under one key would recreate
  /// exactly the bug that separating them fixed.
  DateTime? get syncedAt => _readTime(_syncCursorKey);

  DateTime? get pushedAt => _readTime(_syncLocalCursorKey);

  Future<void> setCursors({required DateTime at, DateTime? localAt}) async {
    await _prefs.setString(_syncCursorKey, at.toUtc().toIso8601String());
    if (localAt != null) {
      await _prefs.setString(
        _syncLocalCursorKey,
        localAt.toUtc().toIso8601String(),
      );
    }
  }

  /// Forgets both cursors, so the next run pulls the whole wardrobe again.
  ///
  /// What "sign out" and "change token" both need: cursors belong to an
  /// account, and carrying one across a change of credential would make the
  /// new account look like it had already been synced.
  Future<void> clearCursors() async {
    await _prefs.remove(_syncCursorKey);
    await _prefs.remove(_syncLocalCursorKey);
  }

  DateTime? _readTime(String key) {
    final stored = _prefs.getString(key);
    return stored == null ? null : DateTime.tryParse(stored)?.toUtc();
  }

  /// Reads a stored key, discarding one the catalogue no longer has.
  ///
  /// A brand can disappear between releases, and a dangling key would leave
  /// the app with a machine it cannot resolve — which reads to the user as
  /// their settings being silently ignored.
  String? _readBrand(String key, Map<String, Object?> catalogue) {
    final stored = _prefs.getString(key);
    return stored != null && catalogue.containsKey(stored) ? stored : null;
  }

  T? _readProfile<T>(String key, T Function(Map<String, Object?>) fromJson) {
    final stored = _prefs.getString(key);
    if (stored == null) return null;
    try {
      return fromJson(jsonDecode(stored) as Map<String, Object?>);
    } on FormatException {
      return null;
    } on TypeError {
      // A shape from an older or newer version of the app that this one
      // cannot read. Treated the same as absent, not as corruption to fix —
      // there is nothing here worth trying to repair.
      return null;
    } on ArgumentError {
      // `WashProgramKind.values.byName` and its siblings throw this for an
      // enum member this build no longer knows, which is the same "an older
      // or newer install wrote this" case as the cast failures above.
      return null;
    }
  }

  /// What sync knows about each photograph, as `PhotoIndex` writes it.
  ///
  /// Bookkeeping about one account on one device, like the cursors, and so left
  /// out of backups for the same reason.
  String? get photoIndex => _prefs.getString(_photoIndexKey);

  Future<void> setPhotoIndex(String? value) => _write(_photoIndexKey, value);

  /// The server the cursors and the photo index are about, or null when no
  /// sync has run since this was first kept.
  String? get syncServer => _prefs.getString(_syncServerKey);

  Future<void> setSyncServer(String? value) => _write(_syncServerKey, value);

  Future<void> _writeProfile(String key, Map<String, Object?>? json) {
    return _write(key, json == null ? null : jsonEncode(json));
  }

  Future<void> _write(String key, String? value) async {
    if (value == null) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(key, value);
    }
  }
}

/// Resolved once at startup, before the first frame, so nothing has to render a
/// spinner while waiting for a preference read.
final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => throw StateError(
    'settingsStoreProvider must be overridden in main() with a loaded store',
  ),
);

/// The current backend URL, as state so editing it rebuilds the gateway.
final backendUrlProvider = StateProvider<String>(
  (ref) => ref.watch(settingsStoreProvider).backendUrl,
);

/// Whether this is the app somebody keeps their clothes in.
///
/// False unless `main()` says so, and it is the only place that does. The
/// first-run welcome, linking devices and the nudges to set up a server are all
/// behind it, so a build that is a demonstration (or a test that never thought
/// about any of this) gets none of them by default rather than by remembering
/// to switch each one off.
final liveAppProvider = Provider<bool>((ref) => false);

/// Whether anybody has said where the server is: the person, or the build.
///
/// False means the address is only the guess at `localhost`. The guess is still
/// tried, because on a developer's machine it is right, but a failure then says
/// that no server has been set up instead of quoting a refused connection.
final serverConfiguredProvider = Provider<bool>((ref) {
  if (ref.watch(backendUrlProvider) != fallbackBackendUrl) return true;
  return builtInBackendUrl != '' ||
      ref.watch(settingsStoreProvider).hasSavedBackendUrl;
});

/// Whether a linked device syncs by itself, as state so the switch acts at once.
final autoSyncOnProvider = StateProvider<bool>(
  (ref) => ref.watch(settingsStoreProvider).autoSync,
);

/// How the app is dressed, as state so choosing one repaints everything at once.
final appearanceProvider = StateProvider<Appearance>(
  (ref) => ref.watch(settingsStoreProvider).appearance,
);

/// Whether a load is split into more than one drying group.
///
/// A plain default rather than a read of the store, unlike the settings around
/// it. The laundry sorter watches this, and sorting laundry is something the
/// core does without knowing anything about preferences — making every test
/// that groups a basket wire up SharedPreferences first would be the tail
/// wagging the dog. `main()` seeds it from the stored value at startup and the
/// settings screen writes through to both.
final splitDryingProvider = StateProvider<bool>((ref) => false);

/// Whether each colour class washes in its own load.
///
/// Seeded and defaulted the same way, and for the same reason, as
/// [splitDryingProvider].
final separateWashingProvider = StateProvider<bool>((ref) => false);

/// The user's machines, by catalogue key. Null means "not set up yet".
final washerBrandProvider = StateProvider<String?>(
  (ref) => ref.watch(settingsStoreProvider).washerBrand,
);

final dryerBrandProvider = StateProvider<String?>(
  (ref) => ref.watch(settingsStoreProvider).dryerBrand,
);

/// A machine AI identified from its exact brand and model, as state so
/// building or removing one rebuilds everything that reads [washerProvider].
final customWasherProvider = StateProvider<WasherProfile?>(
  (ref) => ref.watch(settingsStoreProvider).customWasher,
);

final customDryerProvider = StateProvider<DryerProfile?>(
  (ref) => ref.watch(settingsStoreProvider).customDryer,
);

/// The chosen washer, or null.
///
/// Null is a supported state throughout, not an error: `LaundrySorter` still
/// groups items and states abstract requirements without a machine, it just
/// cannot name a programme. Forcing setup before the app does anything useful
/// would put a configuration screen between someone and their first answer.
///
/// A machine AI built from an exact model wins outright over a seeded brand
/// archetype — it is the more specific answer, and the whole reason someone
/// went to the trouble of typing their exact model in was to stop getting the
/// generic one.
final washerProvider = Provider<WasherProfile?>(
  (ref) =>
      ref.watch(customWasherProvider) ??
      seededWashers[ref.watch(washerBrandProvider)],
);

final dryerProvider = Provider<DryerProfile?>(
  (ref) =>
      ref.watch(customDryerProvider) ??
      seededDryers[ref.watch(dryerBrandProvider)],
);

/// The configured sync token, as state so saving one rebuilds the engine.
final syncTokenProvider = StateProvider<String?>(
  (ref) => ref.watch(settingsStoreProvider).syncToken,
);
