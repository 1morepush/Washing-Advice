/// Saying what you wore, at the moment you are least willing to say anything.
///
/// The app has always been able to record this — "Wore it" on a garment's own
/// screen, and "Put in the wash" on the clean pile. Both are per-garment and
/// they live on different screens, so logging three things worn today meant
/// finding each one twice. That is a fine cost at a desk and an impossible one
/// at the front door at the end of a working day, which is the only moment
/// this information exists.
///
/// So the whole design is about the *ordering*. Nothing here is faster than
/// tapping three garments — the work is making sure the three you want are the
/// three already on screen, because a scroll or a search is where somebody
/// tired gives up and throws the clothes in the pile unrecorded.
///
/// Four signals do that, and they are all facts the app already holds:
///
/// * **Worn with something you have already picked.** Much the strongest, and
///   the reason the list re-sorts as you tap. Clothes are worn in outfits, so
///   the second and third answers are usually neighbours of the first.
/// * **Worn recently.** People re-wear.
/// * **Due a wash.** `wearsSinceWash` is the domain's own answer to "does this
///   need washing", and something on its third wear is a likelier candidate
///   than something fresh out of the drawer.
/// * **Worn often.** Favourites come round again.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../calendar/calendar_providers.dart';
import '../history/undo.dart';
import '../history/wear_log.dart';

/// One garment offered as something you might have worn.
final class WornCandidate {
  const WornCandidate({required this.item, required this.wornWithPicked});

  final WardrobeItem item;

  /// Whether this is usually worn with something already selected.
  ///
  /// Surfaced as well as ranked on. A garment jumping up the list is
  /// disorienting unless it says why, and "usually with what you picked" is a
  /// claim the user can check against their own memory.
  final bool wornWithPicked;
}

final class WornTodayState {
  const WornTodayState({
    required this.day,
    this.candidates = const [],
    this.selected = const {},
    this.already = const [],
    this.changed = const {},
    this.saving = false,
    this.done,
    this.occasion,
  });

  /// The day being written down: today, or one that was missed.
  final CalendarDate day;

  /// The garments it could have been, likeliest first.
  final List<WornCandidate> candidates;

  final Set<ItemId> selected;

  /// Garments with a wear on [day] already, which are not offered again.
  final List<WardrobeItem> already;

  /// Garments whose place after this was changed by hand: into the basket when
  /// the app would have kept them out, or the other way round.
  final Set<ItemId> changed;

  final bool saving;

  /// What was logged, once it is done.
  final WearOutcome? done;

  /// What it was all worn for, if they said. Never required: a wear with no
  /// occasion is worth far more than one nobody logged.
  final Occasion? occasion;

  bool get isDone => done != null;

  /// The garments picked, those due a wash first.
  ///
  /// By what the app makes of them and not by where they are going, so that a
  /// tap changes one garment's place and not the order of them all.
  List<WardrobeItem> get picked {
    final all = [
      for (final candidate in candidates)
        if (selected.contains(candidate.item.id)) candidate.item,
    ];
    return [
      for (final item in all)
        if (_due(item)) item,
      for (final item in all)
        if (!_due(item)) item,
    ];
  }

  /// Whether [item] goes in the basket when this is logged.
  ///
  /// Only something hanging in the wardrobe can: a garment in the wash already
  /// has been there since, and stays where it is.
  bool goesToBasket(WardrobeItem item) =>
      item.lifecycle == LifecycleState.active &&
      _due(item) != changed.contains(item.id);

  bool _due(WardrobeItem item) {
    // Washed since the day in question, so that wear is behind it.
    final washed = item.usage.lastWashedAt?.toLocal();
    if (washed != null && !CalendarDate.of(washed).isBefore(day)) {
      return item.isDueForWash;
    }
    return item.isDueAfterNextWear;
  }

  WornTodayState copyWith({
    List<WornCandidate>? candidates,
    Set<ItemId>? selected,
    Set<ItemId>? changed,
    bool? saving,
    WearOutcome? done,
  }) => WornTodayState(
    day: day,
    candidates: candidates ?? this.candidates,
    selected: selected ?? this.selected,
    already: already,
    changed: changed ?? this.changed,
    saving: saving ?? this.saving,
    done: done ?? this.done,
    occasion: occasion,
  );
}

class WornTodayController extends StateNotifier<WornTodayState> {
  WornTodayController(this._ref)
    : super(WornTodayState(day: _ref.read(calendarTodayProvider))) {
    ready = _load();
  }

  final Ref _ref;

  /// Completes once the wardrobe and the co-wear graph are in hand.
  ///
  /// Exposed because the ranking is the whole feature, and a test that
  /// asserted on it before the load finished would be asserting on an empty
  /// list — which passes for the wrong reason far too easily.
  late Future<void> ready;

  RelationshipGraph _graph = RelationshipGraph.empty();
  List<WardrobeItem> _offered = const [];

  bool get _isToday => state.day == _ref.read(calendarTodayProvider);

  /// Writes down another day instead. What was picked is let go: it was the
  /// answer to a different question.
  Future<void> setDay(CalendarDate day) {
    if (state.saving || state.isDone || day == state.day) return ready;
    state = WornTodayState(day: day);
    return ready = _load();
  }

  Future<void> _load() async {
    final day = state.day;
    final items = await _ref
        .read(wardrobeRepositoryProvider)
        .query(const WardrobeQuery.everyday());
    // Today, a garment in the basket cannot have been what you had on, and
    // offering it would spend the top of the list on answers already recorded.
    // For a day that was missed it is one of the likeliest: worn, dropped in
    // the wash, and never written down.
    final possible = [
      for (final item in items)
        if (item.lifecycle == LifecycleState.active ||
            !_isToday && item.lifecycle.isInLaundryCycle)
          item,
    ];
    final worn = await _ref.read(wearLogProvider).wornOn(day, [
      for (final item in items) item.id,
    ]);

    try {
      _graph = await _ref.read(coWearGraphProvider.future);
    } on Exception {
      // Derived from the event log, so a wardrobe with no history has none.
      // That is the ordinary first-week state, not a failure.
      _graph = RelationshipGraph.empty();
    }

    // Somebody may have moved on to another day while this one was read.
    if (!mounted || state.day != day) return;
    _offered = [
      for (final item in possible)
        if (!worn.contains(item.id)) item,
    ];
    state = WornTodayState(
      day: day,
      candidates: _rank(const {}),
      already: [
        for (final item in items)
          if (worn.contains(item.id)) item,
      ],
    );
  }

  /// Orders what could have been worn by how likely each garment is to be the answer.
  List<WornCandidate> _rank(Set<ItemId> selected) {
    final neighbours = <ItemId>{
      for (final id in selected)
        ..._graph.neighbours(id, kind: RelationKind.wornWith),
    };

    final scored =
        [
          for (final item in _offered)
            (
              item: item,
              withPicked:
                  neighbours.contains(item.id) && !selected.contains(item.id),
              score: _scoreOf(item, neighbours.contains(item.id)),
            ),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          // Name last, so an unscored wardrobe is at least in a stable order
          // rather than whatever the database handed back.
          return byScore != 0
              ? byScore
              : a.item.displayName.compareTo(b.item.displayName);
        });

    return [
      for (final entry in scored)
        WornCandidate(item: entry.item, wornWithPicked: entry.withPicked),
    ];
  }

  double _scoreOf(WardrobeItem item, bool wornWithPicked) {
    // Deliberately far larger than the rest put together. Once one garment is
    // picked, what it is worn with is better evidence than every habit
    // statistic combined, and a ranking that merely nudged them up would leave
    // the user scrolling for a shirt the app already knew about.
    var score = wornWithPicked ? 1000.0 : 0.0;

    final usage = item.usage;

    if (usage.lastWornAt case final DateTime last) {
      // Decays over a fortnight. Something worn yesterday is a live candidate;
      // something worn six weeks ago is back to being an ordinary garment.
      final days = DateTime.now().difference(last).inDays;
      score += days <= 14 ? (14 - days) * 6.0 : 0.0;
    }

    // The domain's own "does this need washing" counter. Something on its
    // third wear is a likelier answer than something fresh from the drawer.
    score += usage.wearsSinceWash * 8.0;

    // Favourites come round again. Capped, so one much-worn garment does not
    // sit at the top of the list forever.
    score += (usage.timesWorn > 40 ? 40 : usage.timesWorn) * 0.5;

    return score;
  }

  /// Says what the clothes were for, or takes it back with null.
  void setOccasion(Occasion? occasion) {
    if (state.saving || state.isDone) return;
    state = WornTodayState(
      day: state.day,
      candidates: state.candidates,
      selected: state.selected,
      already: state.already,
      changed: state.changed,
      occasion: occasion,
    );
  }

  /// Sends [id] to the basket when it was staying, or keeps it when it was
  /// going.
  void changePlace(ItemId id) {
    if (state.saving || state.isDone) return;
    final changed = {...state.changed};
    if (!changed.remove(id)) changed.add(id);
    state = state.copyWith(changed: changed);
  }

  Undoable? _undoable;
  WornTodayState? _before;

  /// Takes back what [commit] logged, and goes back to the list with the same
  /// garments picked: the likeliest reason to undo is one wrong tap.
  Future<void> undo() async {
    final done = _undoable;
    final before = _before;
    if (done == null || before == null) return;
    _undoable = null;
    await _ref.read(undoRecorderProvider).undo(done);
    if (!mounted) return;
    state = WornTodayState(day: before.day);
    await (ready = _load());
    if (!mounted) return;
    final picked = {
      for (final item in _offered)
        if (before.selected.contains(item.id)) item.id,
    };
    state = WornTodayState(
      day: state.day,
      candidates: _rank(picked),
      selected: picked,
      already: state.already,
      changed: before.changed,
      occasion: before.occasion,
    );
  }

  /// Adds or removes a garment, and re-ranks around what is now picked.
  void toggle(ItemId id) {
    if (state.saving || state.isDone) return;

    final selected = {...state.selected};
    if (!selected.remove(id)) selected.add(id);
    state = state.copyWith(
      candidates: _rank(selected),
      selected: selected,
      // Its place is asked afresh if it is picked again.
      changed: {...state.changed}..remove(id),
    );
  }

  /// Records the wear, and puts what is due a wash in the basket.
  ///
  /// Both, because they are one event to the person doing it. Recording the
  /// wear without moving a dirty shirt leaves the wardrobe claiming it is
  /// there to wear when it is in a heap; moving it without recording the wear
  /// loses the only evidence that it was worn at all, which is what cost per
  /// wear and every fading judgement rest on.
  Future<void> commit() async {
    if (state.saving || state.selected.isEmpty) return;
    final now = state;
    _before = now;
    final ids = now.selected.toList();
    state = now.copyWith(saving: true);

    final basket = {
      for (final item in now.picked)
        if (now.goesToBasket(item)) item.id,
    };
    var outcome = const WearOutcome();
    _undoable = await _ref.read(undoRecorderProvider).track(ids, () async {
      // One instant for all of it, which is what makes them a single occasion
      // to the co-wear graph: the thing that puts the right garments on screen
      // next time.
      outcome = await _ref
          .read(wearLogProvider)
          .log(
            ids,
            occasion: now.occasion?.name,
            at: wornAt(now.day, today: _ref.read(calendarTodayProvider)),
            wash: basket,
            keep: now.selected.difference(basket),
          );
    });

    if (!mounted) return;
    state = now.copyWith(candidates: const [], done: outcome);
  }
}

/// When on [day] a wear written down now happened: this moment for today, and
/// noon for a day that is over, which is the one time that is that day
/// wherever it is read.
DateTime? wornAt(CalendarDate day, {required CalendarDate today}) =>
    day == today ? null : DateTime(day.year, day.month, day.day, 12);

final wornTodayControllerProvider =
    StateNotifierProvider.autoDispose<WornTodayController, WornTodayState>(
      WornTodayController.new,
    );
