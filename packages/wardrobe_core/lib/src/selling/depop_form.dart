/// A listing laid out as Depop's "Sell an item" form asks for it, field by
/// field, top to bottom.
///
/// Depop takes listings only from its own app and from invited partners, so a
/// listing written here reaches Depop by being copied across. This is the
/// order and the wording of that copying, decided once and without a screen:
/// what goes in each of Depop's boxes, whether it is typed (and so worth a copy
/// button) or chosen from one of Depop's pickers (and so only worth reading),
/// and what to say when the listing has nothing for a box yet.
///
/// The photographs are not a field here. They are a file handover, not text,
/// and the app does them separately, before any of these.
library;

import 'depop.dart';
import 'description.dart';
import 'listing.dart';
import 'money.dart';
import 'shipping.dart';

/// How a value gets into Depop's form.
enum DepopEntry {
  /// Typed or pasted into a text box, so it is offered to copy.
  typed,

  /// Chosen from one of Depop's own lists, so it is shown to match by eye.
  /// Copying it would leave nowhere to paste it.
  picked,
}

/// One of Depop's boxes and what goes in it.
final class DepopFormField {
  const DepopFormField({
    required this.key,
    required this.label,
    required this.entry,
    this.value,
    this.copyText,
    this.missing,
    this.note,
  });

  /// Stable across rebuilds and releases, for remembering which were done.
  final String key;

  /// Depop's own name for the box.
  final String label;

  final DepopEntry entry;

  /// What to put there, as shown; null when the listing has nothing for it.
  final String? value;

  /// What a copy button puts on the clipboard: the [value] without what
  /// Depop's box already shows, such as the dollar sign beside its price box.
  /// Null for a picked field and for a missing value.
  final String? copyText;

  /// What to do about a missing [value]: fill it in the listing first, or
  /// leave Depop's box as it is.
  final String? missing;

  /// A line under the value: what Depop's box is for, or a caution.
  final String? note;

  /// Whether this is something the listing has an answer for.
  bool get hasValue => value != null;
}

/// Where Depop would file [listing], as the path its pickers walk, or null
/// when that depends on a department that has not been chosen.
///
/// Most things are filed the same way for both departments. Blouses, bras and
/// tights are not, and until Men or Women is chosen there is no one answer to
/// give for those, so none is.
String? depopCategoryForListing(Listing listing) {
  final department = listing.department;
  if (department != null) {
    return depopCategoryFor(listing.itemType, department);
  }

  final men = depopCategoryFor(listing.itemType, DepopDepartment.men);
  final women = depopCategoryFor(listing.itemType, DepopDepartment.women);
  return men == women ? men : null;
}

/// An amount as typed into a box that already shows the dollar sign: `30`,
/// or `30.50` when there are cents.
String plainUsdAmount(int cents) {
  final dollars = cents ~/ 100;
  final rest = cents % 100;
  return rest == 0 ? '$dollars' : '$dollars.${rest.toString().padLeft(2, '0')}';
}

/// [listing]'s values for Depop's form, in the form's order.
///
/// Every field is always present, filled or not, so the list reads the same
/// for every listing and a gap shows as a gap rather than as a field that is
/// not asked for.
List<DepopFormField> depopFormFields(Listing listing) {
  // Depop has no title box, so the title is the description's first line and
  // what buyers search. A description without one is not ready to paste.
  final description =
      listing.title.trim().isEmpty ? '' : composeDescription(listing);
  final department = listing.department;
  final category = depopCategoryForListing(listing);
  final brand = _present(listing.brand);
  final size = _present(listing.sizeLabel);
  final condition = listing.condition;
  final colours = listing.colours;
  final price = listing.priceCents;
  final discount = listing.shippingDiscountCents;
  final parcel = estimateShipping(listing.itemType);

  return [
    DepopFormField(
      key: 'description',
      label: 'Description',
      entry: DepopEntry.typed,
      value: description.isEmpty ? null : description,
      copyText: description.isEmpty ? null : description,
      missing: 'Give the listing a title first. Depop has no title box, so '
          'it becomes the first line of the description, which is what '
          'buyers search.',
      note: 'Depop has no title box: the first line of the description is '
          'what buyers search.',
    ),
    DepopFormField(
      key: 'category',
      label: 'Category',
      entry: DepopEntry.picked,
      value: category == null
          ? null
          : department == null
              ? category
              : '${department.label} › $category',
      missing: 'Choose Men or Women in the listing, and the category follows.',
      note: department == null && category != null
          ? 'Under Men or Women, whichever fits.'
          : null,
    ),
    DepopFormField(
      key: 'brand',
      label: 'Brand',
      entry: DepopEntry.typed,
      value: brand,
      copyText: brand,
      missing: 'No brand on this listing. Add one in the listing if the '
          'label shows it; buyers filter by brand.',
      note: brand == null
          ? null
          : 'Paste it into the search, then tap the '
              'match.',
    ),
    DepopFormField(
      key: 'condition',
      label: 'Condition',
      entry: DepopEntry.picked,
      value: condition?.label,
      missing: 'Choose a condition in the listing first. Depop asks for one.',
      note: condition?.meaning,
    ),
    DepopFormField(
      key: 'size',
      label: 'Size',
      entry: DepopEntry.picked,
      value: size,
      missing: 'No size on this listing. Check the label before you choose '
          'one in Depop.',
    ),
    DepopFormField(
      key: 'colour',
      label: colours.length > 1 ? 'Colours' : 'Colour',
      entry: DepopEntry.picked,
      value: colours.isEmpty
          ? null
          : [for (final colour in colours) colour.label].join(', '),
      missing: 'No colour on this listing. Depop lets you choose up to '
          '$depopColourLimit.',
    ),
    DepopFormField(
      key: 'price',
      label: 'Price',
      entry: DepopEntry.typed,
      value: price == null ? null : formatUsd(price),
      copyText: price == null ? null : plainUsdAmount(price),
      missing: 'Set a price in the listing first.',
    ),
    DepopFormField(
      key: 'shipping',
      label: 'Shipping',
      entry: DepopEntry.picked,
      value: "Depop's prepaid label, ${parcel.band}",
      note:
          'About ${weightPhrase(parcel.ounces)} packed. Weigh it before you buy the '
          'label.',
    ),
    if (discount != null && discount > 0)
      DepopFormField(
        key: 'shipping-discount',
        label: 'Shipping discount',
        entry: DepopEntry.typed,
        value: formatUsd(discount),
        copyText: plainUsdAmount(discount),
        note: 'Comes off what you get.',
      ),
  ];
}

String? _present(String? text) {
  final trimmed = text?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
