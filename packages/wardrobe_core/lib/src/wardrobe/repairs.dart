/// The mending pile: what has been reported broken, and how to put it right.
///
/// Damage was already recorded, garment by garment, and changes how each one
/// is washed. What was missing was the list: nobody opens forty garments to
/// find the three with a button off.
library;

import 'model/condition.dart';
import 'model/item_attributes.dart';
import 'model/wardrobe_item.dart';

/// How to mend one kind of damage, in words for somebody who has never done it.
final class RepairGuide {
  const RepairGuide({
    required this.job,
    required this.needs,
    required this.steps,
    this.beforeWashing = false,
  });

  /// What to do, as a to-do: "Sew up the seam".
  final String job;
  final String needs;
  final List<String> steps;

  /// Whether a wash would make it worse, so the mending comes first.
  final bool beforeWashing;
}

final class RepairJob {
  const RepairJob({
    required this.item,
    required this.observation,
    required this.guide,
  });

  final WardrobeItem item;
  final WearObservation observation;
  final RepairGuide guide;

  WearType get type => observation.type;

  /// Bad enough that a tailor is worth asking before a first attempt.
  bool get suggestsTailor =>
      observation.severity == WearSeverity.severe &&
      type != WearType.pilling &&
      type != WearType.brokenFastener;
}

/// Everything owned that wants mending: worst first, then longest waiting.
List<RepairJob> repairsIn(Iterable<WardrobeItem> items) {
  final jobs = [
    for (final item in items)
      if (item.lifecycle.isOwned)
        for (final observation in item.condition.current.values)
          if (_guideFor(item, observation.type) case final RepairGuide guide)
            RepairJob(item: item, observation: observation, guide: guide),
  ];
  jobs.sort((x, y) {
    final severity =
        y.observation.severity.index.compareTo(x.observation.severity.index);
    if (severity != 0) return severity;
    return x.observation.observedAt.compareTo(y.observation.observedAt);
  });
  return jobs;
}

extension Mending on ConditionAssessment {
  /// This assessment with [type] put right.
  ///
  /// Its reports are taken off rather than a "none" added: every version of
  /// the app in use reads this list, and one that met a severity it did not
  /// know could not open the garment. That it was once damaged stays in the
  /// event log.
  ConditionAssessment mended(WearType type) => ConditionAssessment([
        for (final observation in observations)
          if (observation.type != type) observation,
      ]);
}

/// Null for what a needle cannot fix: fading, shrinking and stretching are not
/// repairs, and stains and smells have the laundry's own advice.
RepairGuide? _guideFor(WardrobeItem item, WearType type) => switch (type) {
      WearType.brokenFastener => _fastener,
      WearType.looseSeam => _seam,
      WearType.hole => _isKnit(item) ? _knitHole : _wovenHole,
      WearType.tear => _tear,
      WearType.pilling => _pilling,
      WearType.fading ||
      WearType.stain ||
      WearType.stretchedOut ||
      WearType.shrunk ||
      WearType.odour =>
        null,
    };

bool _isKnit(WardrobeItem item) => const {
      ItemType.sweater,
      ItemType.cardigan,
      ItemType.socks,
      ItemType.scarf,
      ItemType.hat,
      ItemType.gloves,
    }.contains(item.type.value);

const _fastener = RepairGuide(
  job: 'Fix the button or zip',
  needs: 'A needle, matching thread and the button. For a zip, a pencil.',
  steps: [
    'Button: knot the thread and come up from the back where the old '
        'stitches were.',
    'Go through the button and back down five or six times, with a matchstick '
        'under it so it is not sewn too tight.',
    'Take out the matchstick, wind the thread around the stitches under the '
        'button three times, and knot it at the back.',
    'Stiff zip: rub a pencil along the teeth. If it splits behind the slider, '
        'squeeze the slider gently with pliers.',
  ],
);

const _seam = RepairGuide(
  job: 'Sew up the seam',
  needs: 'A needle, matching thread and a few pins.',
  beforeWashing: true,
  steps: [
    'Turn it inside out and pin the two edges together along the old line.',
    'Start a finger-width before the gap, where the stitching still holds.',
    'Sew small backstitches along the old line: one stitch forward, half a '
        'stitch back.',
    'Finish a finger-width past the gap and knot it.',
  ],
);

const _knitHole = RepairGuide(
  job: 'Darn the hole',
  needs: 'A blunt needle and yarn of the same thickness.',
  beforeWashing: true,
  steps: [
    'Stretch the hole lightly over something round, like a jar lid.',
    'Catch any loose loops around the edge so they cannot run.',
    'Run lines of yarn across the hole, starting in the good knitting on '
        'each side.',
    'Weave across them the other way, over one and under the next, until it '
        'is filled.',
  ],
);

const _wovenHole = RepairGuide(
  job: 'Patch the hole',
  needs: 'A small piece of similar fabric, or an iron-on patch, and thread.',
  beforeWashing: true,
  steps: [
    'Trim the loose threads, and nothing else.',
    'Cut a patch a finger-width bigger than the hole all around.',
    'Pin it behind the hole from the inside, or iron it on if the care label '
        'allows ironing.',
    'Sew around the edge of the hole with small stitches, then around the '
        'edge of the patch.',
  ],
);

const _tear = RepairGuide(
  job: 'Mend the tear',
  needs: 'A needle, matching thread and thin fabric to go behind it.',
  beforeWashing: true,
  steps: [
    'Lay it flat and bring the torn edges back together.',
    'Pin a strip of thin fabric behind the tear, on the inside.',
    'Sew back and forth across the tear with small stitches, through both '
        'layers.',
    'Go a little past each end so that it does not tear further.',
  ],
);

const _pilling = RepairGuide(
  job: 'Take off the bobbles',
  needs: 'A fabric shaver, or a sweater comb.',
  steps: [
    'Lay it flat on a table and pull the fabric smooth, not tight.',
    'Go over the bobbles in light strokes, one direction at a time.',
    'Never cut close to a seam or press hard: the shaver can catch a loop '
        'and make a hole.',
    'Wash it inside out from now on, which slows them coming back.',
  ],
);
