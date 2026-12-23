/// What a shop's address says about the thing for sale.
///
/// Most product links spell the product out: `/mens-navy-slim-oxford-shirt`.
/// When no server can read the page itself, the words in the link are still
/// enough to start from, and the person confirms them. Nothing is fetched here.
library;

import '../wardrobe/color_family.dart';
import '../wardrobe/model/fabric.dart';
import '../wardrobe/model/item_attributes.dart';

final class LinkWords {
  const LinkWords({this.type, this.color, this.fiber, this.name});

  final ItemType? type;
  final ColorFamily? color;
  final Fiber? fiber;

  /// The product part of the address as words, for a name to show.
  final String? name;

  bool get isEmpty => type == null && color == null;
}

/// The address in [text], or null when there is not a usable one.
///
/// A share sheet often hands over "Look at this! https://…", so the first
/// address in the text is taken. Only web addresses with a real host name.
Uri? shopLinkIn(String text) {
  final found = RegExp(r'https?://[^\s<>"]+', caseSensitive: false)
          .firstMatch(text)
          ?.group(0) ??
      (RegExp(r'^[\w-]+(\.[\w-]+)+(/\S*)?$').hasMatch(text.trim())
          ? 'https://${text.trim()}'
          : null);
  if (found == null) return null;
  final uri = Uri.tryParse(found.replaceFirst(RegExp(r'[.,;!?)]+$'), ''));
  if (uri == null || !uri.host.contains('.')) return null;
  return uri;
}

LinkWords readLinkWords(Uri link) {
  final parts = [
    for (final segment in link.pathSegments)
      if (_words(segment) case final words when words.isNotEmpty) words,
  ];
  // The most descriptive part is the product; the rest are departments. A
  // department still helps when the product's own name does not say.
  final product = parts.isEmpty
      ? const <String>[]
      : parts.reduce((a, b) => b.length >= a.length ? b : a);
  final all = [for (final part in parts) ...part];

  final name = product.length < 2 ? null : product.take(8).join(' ');
  return LinkWords(
    type: _find(product, _types) ?? _find(all, _types),
    color: _find(product, _colors) ?? _find(all, _colors),
    fiber: _find(product, _fibers) ?? _find(all, _fibers),
    name: name == null ? null : name[0].toUpperCase() + name.substring(1),
  );
}

/// The words of one part of an address, without ids and file endings.
List<String> _words(String segment) => [
      for (final word in segment
          .toLowerCase()
          .replaceFirst(RegExp(r'\.(html?|aspx?|php)$'), '')
          .split(RegExp('[^a-z]+')))
        if ((word.length > 1 || word == 't') && !_noise.contains(word)) word,
    ];

/// The value whose phrase matches latest in [words], longest phrase first.
///
/// Latest, because English puts the noun last: a "shirt dress" is a dress and
/// a "jean jacket" is a jacket.
T? _find<T>(List<String> words, Map<String, T> phrases) {
  T? best;
  var bestEnd = -1;
  var bestLength = 0;
  for (final MapEntry(key: phrase, :value) in phrases.entries) {
    final wanted = phrase.split(' ');
    for (var i = 0; i + wanted.length <= words.length; i++) {
      var matches = true;
      for (var j = 0; j < wanted.length && matches; j++) {
        final word = words[i + j];
        matches = word == wanted[j] || word == '${wanted[j]}s';
      }
      if (!matches) continue;
      final end = i + wanted.length;
      if (end > bestEnd || (end == bestEnd && wanted.length > bestLength)) {
        best = value;
        bestEnd = end;
        bestLength = wanted.length;
      }
    }
  }
  return best;
}

const _noise = {
  'product', 'products', 'item', 'items', 'shop', 'store', 'en', 'us', 'uk', //
  'dp', 'ref', 'www', 'collections', 'collection', 'pd', 'ip', 'prod',
};

const _types = <String, ItemType>{
  't shirt': ItemType.tShirt,
  'tshirt': ItemType.tShirt,
  'tee': ItemType.tShirt,
  'long sleeve': ItemType.longSleeveShirt,
  'long sleeve shirt': ItemType.longSleeveShirt,
  'long sleeve t shirt': ItemType.longSleeveShirt,
  'long sleeve tee': ItemType.longSleeveShirt,
  'shirt': ItemType.dressShirt,
  'polo': ItemType.poloShirt,
  'polo shirt': ItemType.poloShirt,
  'blouse': ItemType.blouse,
  'tank': ItemType.tankTop,
  'tank top': ItemType.tankTop,
  'camisole': ItemType.tankTop,
  'sweater': ItemType.sweater,
  'jumper': ItemType.sweater,
  'pullover': ItemType.sweater,
  'cardigan': ItemType.cardigan,
  'hoodie': ItemType.hoodie,
  'hoody': ItemType.hoodie,
  'hooded sweatshirt': ItemType.hoodie,
  'sweatshirt': ItemType.sweatshirt,
  'crewneck': ItemType.sweatshirt,
  'jean': ItemType.jeans,
  'trouser': ItemType.trousers,
  'pant': ItemType.trousers,
  'slacks': ItemType.trousers,
  'chino': ItemType.chinos,
  'short': ItemType.shorts,
  'skirt': ItemType.skirt,
  'legging': ItemType.leggings,
  'dress': ItemType.dress,
  'gown': ItemType.dress,
  'jumpsuit': ItemType.jumpsuit,
  'romper': ItemType.jumpsuit,
  'jacket': ItemType.jacket,
  'blazer': ItemType.blazer,
  'coat': ItemType.coat,
  'parka': ItemType.coat,
  'vest': ItemType.vest,
  'gilet': ItemType.vest,
  'sock': ItemType.socks,
  'tights': ItemType.tights,
  'bra': ItemType.bra,
  'brief': ItemType.underwear,
  'boxer': ItemType.underwear,
  'pajama': ItemType.pajamas,
  'pyjama': ItemType.pajamas,
  'robe': ItemType.robe,
  'swimsuit': ItemType.swimwear,
  'bikini': ItemType.swimwear,
  'scarf': ItemType.scarf,
  'hat': ItemType.hat,
  'beanie': ItemType.hat,
  'cap': ItemType.hat,
  'glove': ItemType.gloves,
  'belt': ItemType.belt,
  'tie': ItemType.tie,
  'sneaker': ItemType.sneakers,
  'trainer': ItemType.sneakers,
  'running shoe': ItemType.sneakers,
  'shoe': ItemType.sneakers,
  'boot': ItemType.boots,
  'loafer': ItemType.dressShoes,
  'oxford shoe': ItemType.dressShoes,
  'dress shoe': ItemType.dressShoes,
  'heel': ItemType.dressShoes,
  'sandal': ItemType.sandals,
  'handbag': ItemType.handbag,
  'tote': ItemType.handbag,
  'backpack': ItemType.backpack,
};

const _colors = <String, ColorFamily>{
  'black': ColorFamily.black,
  'white': ColorFamily.white,
  'ivory': ColorFamily.white,
  'cream': ColorFamily.white,
  'gray': ColorFamily.gray,
  'grey': ColorFamily.gray,
  'charcoal': ColorFamily.gray,
  'heather': ColorFamily.gray,
  'navy': ColorFamily.navy,
  'blue': ColorFamily.blue,
  'indigo': ColorFamily.blue,
  'navy blue': ColorFamily.navy,
  'teal': ColorFamily.teal,
  'turquoise': ColorFamily.teal,
  'green': ColorFamily.green,
  'olive': ColorFamily.green,
  'sage': ColorFamily.green,
  'yellow': ColorFamily.yellow,
  'mustard': ColorFamily.yellow,
  'orange': ColorFamily.orange,
  'rust': ColorFamily.orange,
  'red': ColorFamily.red,
  'burgundy': ColorFamily.red,
  'maroon': ColorFamily.red,
  'pink': ColorFamily.pink,
  'purple': ColorFamily.purple,
  'lilac': ColorFamily.purple,
  'brown': ColorFamily.brown,
  'chocolate': ColorFamily.brown,
  'beige': ColorFamily.beige,
  'khaki': ColorFamily.beige,
  'tan': ColorFamily.beige,
  'camel': ColorFamily.beige,
};

const _fibers = <String, Fiber>{
  'cotton': Fiber.cotton,
  'linen': Fiber.linen,
  'wool': Fiber.wool,
  'merino': Fiber.wool,
  'cashmere': Fiber.cashmere,
  'silk': Fiber.silk,
  'polyester': Fiber.polyester,
  'nylon': Fiber.nylon,
  'viscose': Fiber.viscose,
  'denim': Fiber.cotton,
};
