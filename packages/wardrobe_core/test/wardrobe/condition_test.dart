import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  group('observations made at the same instant', () {
    final at = DateTime.utc(2026, 5, 1, 9);
    WearObservation stain(WearSeverity severity) => WearObservation(
          type: WearType.stain,
          severity: severity,
          observedAt: at,
        );

    test('describe the same garment whichever order they arrive in', () {
      final slight = stain(WearSeverity.slight);
      final severe = stain(WearSeverity.severe);
      final one = ConditionAssessment([slight, severe]);
      final other = ConditionAssessment([severe, slight]);

      expect(one, other);
      expect(one.current[WearType.stain], severe);
    });

    test('and go on doing so once saved and read back', () {
      final saved = ConditionAssessment([
        stain(WearSeverity.slight),
        stain(WearSeverity.severe),
      ]);
      expect(ConditionAssessment.fromJson(saved.toJson()), saved);
    });
  });
}
