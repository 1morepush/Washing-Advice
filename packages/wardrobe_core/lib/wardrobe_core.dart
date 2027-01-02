/// Domain core for the Washing Advice wardrobe and laundry assistant.
///
/// Pure Dart, no Flutter, no runtime dependencies. Everything that decides how
/// a garment is treated lives here so it can be tested exhaustively and run
/// offline — the UI and the AI layer sit on top of this, never the other way
/// round.
///
/// The package is organised by bounded context:
///
/// * `shared` — confidence and provenance, typed ids, clock, feature flags.
/// * `wardrobe` — what the user owns: items, fabric, colour, photos, condition,
///   lifecycle and relationships.
/// * `care` — how things must be treated: the ISO 3758 model, the care rule
///   table, resolution between conflicting sources, and plain-English rendering.
/// * `laundry` — doing the wash: sorting a pile into loads and recording them.
/// * `machines` — translating abstract requirements into settings on a real
///   washer or dryer.
/// * `matching` — recognising a garment already in the wardrobe.
/// * `outfits` — styling: colour harmony, suggestions, saved outfits, packing.
/// * `selling` — listing a garment on Depop: its vocabulary, the description, a
///   suggested price and what is left after fees, and the listings kept.
/// * `vision` — the contract the AI layer must satisfy (no implementation).
/// * `events` — the append-only history and the projections derived from it.
/// * `backup` — the one-file backup of everything, and the rules for restoring
///   it.
library;

// Exports are ordered by path, which keeps each bounded context together.

// Backup: the file that carries a wardrobe off the phone, and back.
export 'src/backup/backup_archive.dart';
export 'src/backup/backup_manifest.dart';
export 'src/backup/backup_reminder.dart';
export 'src/backup/backup_snapshot.dart';
export 'src/backup/restore_plan.dart';
// Care: the ISO 3758 model, rule table, resolution and plain-English output.
export 'src/care/care_language.dart';
export 'src/care/care_resolver.dart';
export 'src/care/model/care_instructions.dart';
export 'src/care/model/care_symbols.dart';
export 'src/care/model/wash_spec.dart';
export 'src/care/rules/care_rule.dart';
export 'src/care/rules/default_rules.dart';
export 'src/care/rules/rule_evaluator.dart';
export 'src/care/stains/stain_treatment.dart';
// Events: the append-only history and its projections.
export 'src/events/co_wear.dart';
export 'src/events/event_log.dart';
export 'src/events/projections.dart';
export 'src/events/wardrobe_event.dart';
export 'src/events/wear_calendar.dart';
export 'src/events/year_review.dart';
// Laundry: sorting a pile into loads, and recording what was run.
export 'src/laundry/drying_time.dart';
export 'src/laundry/drying_weather.dart';
export 'src/laundry/model/laundry_load.dart';
export 'src/laundry/model/laundry_record.dart';
export 'src/laundry/sorting/laundry_sorter.dart';
export 'src/laundry/sorting/separation_rules.dart';
export 'src/laundry/wash_nudges.dart';
export 'src/laundry/wash_timer.dart';
export 'src/laundry/wears_before_wash.dart';
// Machines: profiles and translation into concrete settings.
export 'src/machines/model/dryer_profile.dart';
export 'src/machines/model/machine_setting.dart';
export 'src/machines/model/washer_profile.dart';
export 'src/machines/program_matcher.dart';
export 'src/machines/seed/machine_catalog.dart';
// Matching: recognising an item already in the wardrobe.
export 'src/matching/attribute_matcher.dart';
export 'src/matching/fingerprint.dart';
export 'src/matching/matcher.dart';
// Outfits: styling, saved combinations and packing.
export 'src/outfits/color_harmony.dart';
export 'src/outfits/flat_lay.dart';
export 'src/outfits/model/occasion.dart';
export 'src/outfits/model/outfit.dart';
export 'src/outfits/occasion_history.dart';
export 'src/outfits/outfit_builder.dart';
export 'src/outfits/outfit_repository.dart';
export 'src/outfits/packing.dart';
export 'src/outfits/styling.dart';
export 'src/outfits/surface_fit.dart';
export 'src/outfits/wardrobe_gaps.dart';
export 'src/outfits/weather.dart';
export 'src/outfits/weather_fit.dart';
export 'src/outfits/week_plan.dart';
// Selling: listing a garment on Depop, and pricing it.
export 'src/selling/depop.dart';
export 'src/selling/depop_form.dart';
export 'src/selling/description.dart';
export 'src/selling/listing.dart';
export 'src/selling/listing_repository.dart';
export 'src/selling/money.dart';
export 'src/selling/photo_order.dart';
export 'src/selling/pricing.dart';
export 'src/selling/search_links.dart';
export 'src/selling/shipping.dart';
export 'src/selling/wire.dart';
// Shared kernel.
export 'src/shared/clock.dart';
export 'src/shared/confidence.dart';
export 'src/shared/feature_flags.dart';
export 'src/shared/ids.dart';
export 'src/shopping/link_words.dart';
export 'src/shopping/purchase_check.dart';
export 'src/sync/merge.dart';
export 'src/sync/photo_sync.dart';
export 'src/sync/sync_engine.dart';
// Vision: the contract the AI layer must satisfy.
export 'src/vision/scan_merge.dart';
export 'src/vision/vision_port.dart';
export 'src/vision/worn_wire.dart';
// Wardrobe: what the user owns.
export 'src/wardrobe/analytics.dart';
export 'src/wardrobe/color_family.dart';
export 'src/wardrobe/condition_review.dart';
export 'src/wardrobe/duplicates.dart';
export 'src/wardrobe/in_memory_repository.dart';
export 'src/wardrobe/model/condition.dart';
export 'src/wardrobe/model/fabric.dart';
export 'src/wardrobe/model/item_attributes.dart';
export 'src/wardrobe/model/item_color.dart';
export 'src/wardrobe/model/lifecycle.dart';
export 'src/wardrobe/model/ownership.dart';
export 'src/wardrobe/model/photo.dart';
export 'src/wardrobe/model/relationship.dart';
export 'src/wardrobe/model/wardrobe_item.dart';
export 'src/wardrobe/query.dart';
export 'src/wardrobe/repairs.dart';
export 'src/wardrobe/repository.dart';
export 'src/wardrobe/seasonal_swap.dart';
