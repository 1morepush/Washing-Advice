import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  final start = DateTime.utc(2026, 12, 23, 17, 10);
  final timer = WashTimer(
    id: 'load',
    startedAt: start,
    runsFor: const Duration(minutes: 90),
    itemIds: const [ItemId('a'), ItemId('b')],
    programme: 'Cotton',
  );

  test('done when the programme has run', () {
    expect(timer.doneAt, DateTime.utc(2026, 12, 23, 18, 40));
    expect(timer.isDone(start), isFalse);
    expect(timer.remaining(start), const Duration(minutes: 90));
    expect(timer.isDone(timer.doneAt), isTrue);
    expect(
      timer.remaining(timer.doneAt.add(const Duration(hours: 1))),
      Duration.zero,
    );
  });

  test('survives being stored', () {
    final read = WashTimer.tryFromJson(timer.toJson())!;
    expect(read.doneAt, timer.doneAt);
    expect(read.itemIds, timer.itemIds);
    expect(read.programme, 'Cotton');
  });

  test('anything else reads as no timer', () {
    expect(WashTimer.tryFromJson(null), isNull);
    expect(WashTimer.tryFromJson({'id': 'x'}), isNull);
    expect(
      WashTimer.tryFromJson({...timer.toJson(), 'startedAt': 'soon'}),
      isNull,
    );
  });
}
