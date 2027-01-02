/// What changed, and when.
///
/// Bundled with the build rather than fetched, which is the point of it sitting
/// next to "Check for updates": these notes ship *inside* the app, so the
/// newest date here is the date of the app actually running. If it is older
/// than expected, the update has not landed and the button beside it is the
/// fix. Notes fetched from a server would describe a version the phone might
/// not have, which is exactly the confusion this is meant to resolve.
///
/// Every entry is a change set that reached `main`, and the date is the day it
/// did. The numbers up to 0.7.0 were assigned to that history after the fact;
/// from 0.8.0 they have been minted as each set shipped, which is why the
/// dates from there on are the real ones. Not a build identifier either way.
///
/// ## Which digit moves
///
/// Decided by what the *user* gets, not by how much code changed. A one-line
/// fix and a rewritten subsystem are the same size to somebody holding a
/// phone; what differs is whether the app can now do something it could not
/// do before.
///
/// * **Minor — 0.13.0.** A new capability. The app does something it could not
///   do at all before: a new screen, a new action, a new question it can
///   answer. However small the diff.
/// * **Patch — 0.12.1.** The app finally does what it already claimed to. A
///   repair to shipped behaviour, with no new capability. Named like any other
///   release, because a fix worth shipping is worth being able to refer to.
/// * **No entry at all.** Nothing a user could notice — a refactor, a test, a
///   server change that leaves every answer identical. A notes screen that
///   listed those would bury the entries that matter.
///
/// Two rules settle the awkward cases:
///
/// * A fix that travels *with* a feature rides along in that feature's minor
///   release rather than earning a patch of its own — 0.11.0 carries two.
///   Only a repair shipping on its own becomes a patch.
/// * A patch never rewrites the release it repairs. 0.12.0 shipped and was
///   found wanting the same day; folding the fixes back into its bullets would
///   quietly change what that release *was*. These notes are a record of what
///   reached `main`, not a tidy summary of it.
///
/// The names are jokes. A release nobody can refer to is a release nobody
/// mentions, and "the Separation Anxiety one" is a great deal easier to say
/// than "0.6.0".
library;

import 'package:flutter/material.dart';

import '../../widgets/rinse_kit.dart';
import 'setting_info.dart';

/// One shipped change set.
final class Release {
  const Release({
    required this.version,
    required this.name,
    required this.date,
    required this.headline,
    required this.changes,
  });

  /// e.g. `0.6.0`. Ordered, and a test keeps it that way.
  final String version;

  /// The joke. Laundry, always.
  final String name;

  final DateTime date;

  /// One line naming the change, for people who will not read the bullets.
  final String headline;

  /// What changed, in the words of someone using the app rather than writing
  /// it — "the app no longer forgets" beats "fixed provider invalidation".
  final List<String> changes;

  /// e.g. `11 August 2026`.
  String get formattedDate => formatLongDate(date);
}

/// e.g. `11 August 2026`. Shared with the list of earlier versions, which
/// shows the same dates in the same words.
String formatLongDate(DateTime date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Newest first. A test enforces the ordering, because an entry appended to
/// the bottom out of habit would be silently buried.
final patchNotes = <Release>[
  Release(
    version: '0.52.0',
    name: 'Full Load',
    date: DateTime.utc(2027, 1, 2),
    headline: 'Fill a new computer from your phone with one scan',
    changes: [
      'New: a computer with no clothes yet can show a code for your phone. '
          'Scan it with the phone that has your wardrobe, and your clothes and '
          'photos arrive on the computer while you watch. Both need the same '
          'server.',
      'Opening a garment now shows it large. Its picture used to stay about '
          'the size it was in the list.',
      'On a computer, pages use the width of the window, in columns where '
          'that helps. Buttons sit beside what they act on, and the wording '
          'says computer where it used to say phone.',
    ],
  ),
  Release(
    version: '0.51.0',
    name: 'Spot Check',
    date: DateTime.utc(2027, 1, 2),
    headline: 'Scan the code on your computer from inside the app',
    changes: [
      'New: Scan the code, under Settings, Sync, Link a device. Show the '
          'square on your computer and point your phone at it. On an iPhone '
          'this links the app on your Home Screen, which the iPhone\u2019s own '
          'camera could not do.',
      'The camera is only on while you are scanning. Its pictures are read on '
          'your phone, and none is saved or sent.',
    ],
  ),
  Release(
    version: '0.50.0',
    name: 'A Matching Pair',
    date: DateTime.utc(2027, 1, 2),
    headline: 'Two devices, one wardrobe, photos included',
    changes: [
      'Sync now carries your photos and cutouts, not only the garments. You '
          'still need a server of your own, and it is still off until you turn '
          'it on.',
      'New: Link a device, in Settings under Sync. Scan a square, paste a code '
          'or type it. If both devices hold clothes, both end up with all of '
          'them.',
      'Linked devices sync by themselves when you open the app and after you '
          'change something. Sync by itself turns that off.',
      'You can delete the copy on the server from Settings. Your devices keep '
          'everything.',
      'New: a Windows app, with the places down the side and keyboard '
          'shortcuts. It starts empty; link it or restore a backup to fill it.',
      'A new device starts with a short welcome. If you already have a '
          'wardrobe, you will not see it.',
      'On a wide screen, pages keep to a width that is easy to read. Empty '
          'pages and errors say what to do next, and several buttons are '
          'bigger or easier to see.',
      'Fixed: the stain page\u2019s last button ran off the side of a phone, and '
          'two wear reports made at once could be kept in the wrong order.',
    ],
  ),
  Release(
    version: '0.49.0',
    name: 'Worn In',
    date: DateTime.utc(2026, 12, 27),
    headline: 'Only dirty clothes go in the basket, and a page for today',
    changes: [
      'Logging what you wore puts only what is due a wash in the basket. A tee '
          'goes after one wear, jeans after six, shoes never. Change it with a '
          'tap when you log, or for good on the garment\u2019s page.',
      'What did you wear? now works for yesterday or any earlier day, and from '
          'an empty day in the calendar.',
      'New: Today. The weather, what to put on, the wash that is running, what '
          'is dry, and tomorrow. It has Sell\u2019s place on the bottom bar; '
          'Sell is now first under More. Settings, Layout swaps them back.',
      'Hold a garment in the Wardrobe to pick several, then Edit: season, '
          'brand, favorites, how often they are washed, pack away or delete.',
      'Save a filter and it becomes a button on the Wardrobe. There is a new '
          'filter too: Clean now.',
      'You are told when clean T-shirts, socks and the like are running out, '
          'or when there is enough for a full load.',
      'Put away shows what goes back where, and lets you leave out what is '
          'still damp.',
    ],
  ),
  Release(
    version: '0.48.1',
    name: 'Mind the Gap',
    date: DateTime.utc(2026, 12, 26),
    headline: 'Cleaner cutouts, all on one grey',
    changes: [
      'Fixed: cutouts could keep part of the board, such as the white between '
          'the legs of a pair of pants, or the whole board when the floor '
          'showed around it.',
      'Every garment now sits on the same grey, light enough for black and '
          'dark enough for white. The background used to change with the '
          'garment.',
      'The Wardrobe offers to redo your older cutouts. Anything you tidied by '
          'hand is left alone.',
    ],
  ),
  Release(
    version: '0.48.0',
    name: 'Ironed Out',
    date: DateTime.utc(2026, 12, 23),
    headline: 'Before you buy, before you wash, and the week ahead',
    changes: [
      'More, Should I buy this? Photograph something in a shop or paste a '
          'link: see whether you own one like it, how many outfits it makes '
          'and how fussy it is to wash.',
      'Starting a load starts a timer, and the app says when to hang it up. '
          'The installed app can remind you while it is closed; the web app '
          'only while it is open.',
      'More, Plan the week: put an outfit on each day with its weather, and be '
          'told what to wash in time.',
      'More, Repairs: everything that needs mending, with the steps to do it.',
      'More, Year in review: what you wore most, your best value, your color '
          'and what you forgot, with a picture to share.',
      'A proper app icon. On an iPhone home screen, remove the app and add it '
          'again to see it. Make a backup first.',
    ],
  ),
  Release(
    version: '0.47.1',
    name: 'Back from the Wash',
    date: DateTime.utc(2026, 12, 23),
    headline: 'Garment pictures come back, and less waiting',
    changes: [
      'Fixed: a garment you had opened could be missing its picture in the '
          'wardrobe until the app was reopened.',
      'Fixed: swiping back in the web app could reopen a page you had just '
          'closed.',
      'Fixed: emptying a brand, size or note and saving put the old text back.',
      'Fixed: the filters did not offer the brand or country of a garment '
          'added since the app was opened.',
      'Fixed: after a failed save, Save on the edit page and "Wore it" could '
          'stay grey. They now say what went wrong and let you try again.',
      'Quicker with a big wardrobe: a change reads back only the garments it '
          'touched, and a basket of washing moves in one go.',
      'The web app shows that it is opening instead of an empty screen.',
    ],
  ),
  Release(
    version: '0.47.0',
    name: 'Made to Measure',
    date: DateTime.utc(2026, 12, 23),
    headline: 'Make the app your own: its color, its shape and what is where',
    changes: [
      'Settings, Appearance: pick a color for buttons and links. Blue, green, '
          'purple, pink, orange or graphite, in Light, Dark and AMOLED.',
      'Round, soft or square corners.',
      'Larger words, on top of whatever size your phone is set to.',
      'Settings, Layout: small, medium or large pictures in the wardrobe, or a '
          'list from the start.',
      'Choose which place the app opens on.',
      'Take Laundry, Outfits or Sell off the bottom bar if you do not use '
          'them. They move to More.',
      'Your choices are in your backup, and one button puts it all back.',
    ],
  ),
  Release(
    version: '0.46.0',
    name: 'Smooth as Silk',
    date: DateTime.utc(2026, 12, 23),
    headline: 'The app moves when you touch it, and swipes do as they are told',
    changes: [
      'Pull a full-screen photo up or down to put it away. Let go early and it '
          'springs back.',
      'A quick flick between photos always turns the page. The fastest ones '
          'used to be ignored, here and in Sell.',
      'Swiping between photos no longer catches halfway.',
      'Swiping back from the edge of an iPhone screen shows the page leaving '
          'once. The app used to play its own slide after the browser\'s.',
      'Open a garment from the wardrobe and its picture travels to its page, '
          'and home again when you go back.',
      'Basket, Washing and Drying change colour along with your finger as you '
          'swipe between them.',
      'Cards give a little when pressed, the ring around a picked garment '
          'draws itself in, and changing place or filter slides the new page '
          'in.',
      'All of it stays still if your phone is set to reduce motion.',
    ],
  ),
  Release(
    version: '0.45.0',
    name: 'Old Habits Dry Hard',
    date: DateTime.utc(2026, 12, 23),
    headline: 'Outfit ideas that learn what you wear, and mind your patterns',
    changes: [
      'Worn today asks what it was for, if you feel like saying. Wear a hoodie '
          'to work on two days and it turns up in your work outfits, and on '
          'the packing list for a work trip.',
      'Outfit ideas notice patterns and fabrics as well as colours. A stripe '
          'with a check, or sportswear with a blazer, drops down the list and '
          'the card says why.',
      'The stylist is told what you wear each piece for, and to trust that '
          'over the usual rules.',
      'Nearly every washing symbol is drawn now: hand wash, do not wash, 50° '
          'to 95°, bleach, drip dry, every iron heat, do not iron, and each '
          'kind of dry cleaning.',
      'On a wet day an outfit still says why its pieces go together, not only '
          'what the weather is doing.',
      'Wearing a day from the calendar again keeps what it was for.',
      'Outfit ideas open on the outfit: one large picture laid out flat, full '
          'names, and the weather said once instead of on every card. Occasion, '
          'season and layers are together at the top.',
      'A garment page shows each washing symbol beside its words once, and '
          'only flags what the app is unsure about.',
      'Clothes are drawn bigger in the wardrobe, and long names get a second '
          'line.',
    ],
  ),
  Release(
    version: '0.44.0',
    name: 'Second Rinse',
    date: DateTime.utc(2026, 12, 22),
    headline: 'Undo, a tidier app, and red shirts that can join in',
    changes: [
      'Undo. Moving clothes through the laundry, logging what you wore, '
          'packing away and the seasonal swap all offer it for a few seconds, '
          'and Worn today has it on the last page. What is undone stops '
          'counting: wears, washes and cost per wear go back.',
      'New bright clothes are told to wash alone for their first few washes. '
          'That advice never lifted. Now it does.',
      'The Wardrobe shows one notice at a time, and it scrolls away with '
          'your clothes instead of holding half the screen.',
      'Laundry gets to your loads sooner: the two ways to fill the basket '
          'sit side by side and the week fits on one line.',
      'Worn today shows identical clothes once, with how many there are.',
      'Chosen filters are readable in Dark, labels sit inside their boxes, '
          'and outfit pieces are all one size with their names in full.',
      'When a scan fails, Try again sends the photos you took instead of '
          'throwing them away. A camera problem no longer loses a batch.',
      'Saving scanned clothes shows how far it has got.',
      'Clothes you sold or gave away are no longer recognised in a pile.',
      'Stain advice that stops halfway keeps the steps you already have.',
    ],
  ),
  Release(
    version: '0.43.2',
    name: 'Loose Threads',
    date: DateTime.utc(2026, 12, 22),
    headline: 'Old ragged cutouts can be redone, and syncing keeps everything',
    changes: [
      'Pictures cut out by an older version kept their ragged edges and bits '
          'of background. The Wardrobe now offers to cut them all out again '
          'from the photos you already took.',
      'A garment that has a cutout can be cut out again from its own page, '
          'including one you tidied by hand; it asks before replacing that.',
      'Syncing no longer forgets where a garment was made or the care '
          'instructions you corrected yourself.',
      'Dry by counts from when a garment was hung up. Editing it while it '
          'dried used to start the clock again.',
      'With everything packed away, the Wardrobe says so and shows it to '
          'you, instead of blaming your filters.',
      'The filter sheet lists Made in once, and can clear it.',
      'An edit made while a garment is being cut out is kept.',
    ],
  ),
  Release(
    version: '0.43.1',
    name: 'Fully Unfolded',
    date: DateTime.utc(2026, 12, 16),
    headline: 'The Wardrobe uses the whole screen again',
    changes: [
      'The Wardrobe stopped halfway down the screen, with empty space below '
          'the garments, since the backup card arrived in 0.42.0. It now fills '
          'the screen, and the backup and seasonal swap cards still fit above '
          'it when they show.',
    ],
  ),
  Release(
    version: '0.43.0',
    name: 'Out of Season, Out of Mind',
    date: DateTime.utc(2026, 12, 13),
    headline: 'Seasonal swap, outfit pictures and when the washing is dry',
    changes: [
      'Seasonal swap, in More: pack away what the season does not need and '
          'bring back what it does, in one go. Packed-away clothes leave the '
          'everyday Wardrobe and the outfit ideas, and wait under Packed away '
          'on the Wardrobe. With a city set for the weather, the Wardrobe '
          'offers the swap when the week turns warm or cold.',
      'A single garment can be packed away or brought back from its page '
          '(the ⋮ menu).',
      'Outfits can be made into a picture: the garments laid out flat, top '
          'above bottoms and shoes below, ready to save to Photos or send. '
          'Picture on an outfit idea, or Make a picture on a saved outfit.',
      'The Drying pile says when it should be dry: on the line (with the '
          'day\'s weather), on a rack indoors and in the dryer, and which '
          'garment takes longest.',
    ],
  ),
  Release(
    version: '0.42.0',
    name: 'Pegged Out',
    date: DateTime.utc(2026, 12, 11),
    headline: 'Cutouts made on your phone, and the best day to wash',
    changes: [
      'Cutouts are now made on your phone, with the same model the server '
          'uses. They take about two seconds, need no waiting for the server '
          'to wake, and the photo is not sent anywhere to be cut out. The '
          'first one downloads about 19 MB, once. If your phone cannot do '
          'it, the server still does.',
      'With a city set for the weather, the Basket has a When to wash card: '
          'the best day this week to dry washing outside and why, and each '
          'day marked good, fair or indoors.',
      'Once a week at most, when your wardrobe has changed since its last '
          'backup, the Wardrobe offers to back it up in one tap. Later puts '
          'it away for a week. On an iPhone the file goes to iCloud Drive → '
          'Downloads unless you changed where Safari saves things.',
      'The app now asks your browser to keep its data even when the phone is '
          'short of space, and Settings → Backup says whether it agreed.',
      'Cost per wear reads \$4.99 or £12.00 instead of 4.99 USD.',
    ],
  ),
  Release(
    version: '0.41.0',
    name: 'Separate Cycles',
    date: DateTime.utc(2026, 11, 30),
    headline: 'Sell is its own section, apart from the wardrobe',
    changes: [
      'Sell no longer reaches into the wardrobe. A listing starts from '
          'photos you take for it, and New listing goes straight to the '
          'camera. Sell this on a garment\'s page, Choose from my wardrobe, '
          'the reminder about clothes not worn in a year, and Mark the '
          'garment as sold are gone.',
      'Listings you started from a garment are kept. The first time this '
          'version opens, each one gets its own copies of the garment\'s '
          'photos, so editing or deleting the garment never touches the '
          'listing.',
      'A listing\'s price suggestion no longer mentions what you paid, and '
          'its condition is yours to pick, with no suggestion from wear '
          'history.',
      'Post on Depop says when Men or Women has not been chosen, since '
          'Depop\'s category picker starts there, and no longer offers a '
          'description to paste before the listing has a title.',
      'Redo cutouts no longer overwrites a cutout you tidy by hand while '
          'it is running.',
    ],
  ),
  Release(
    version: '0.40.0',
    name: 'Press and Post',
    date: DateTime.utc(2026, 11, 30),
    headline: 'Post on Depop: your listing set out box by box, ready to copy',
    changes: [
      'A draft listing has a Post on Depop button. Depop only takes listings '
          'from its own app, so nothing can post for you, but this makes the '
          'copying quick.',
      'Save the photos to your phone in one tap, through the share sheet\'s '
          'Save Images, so Depop\'s photo picker finds them. They are '
          'numbered in the order to add them, cover first.',
      'Below that is every box of Depop\'s form, top to bottom. The '
          'description, brand, price and shipping discount each have their '
          'own copy button, and the price is copied without the dollar sign '
          'Depop already shows. Condition, size, colour and category show '
          'the exact choice to pick from Depop\'s lists.',
      'Each box you copy is ticked, so you can see where you were after '
          'switching back from Depop. Anything Depop asks for that the '
          'listing is still missing is named at the top.',
      'I\'ve posted it at the bottom takes you back to the listing and marks '
          'it as listed.',
    ],
  ),
  Release(
    version: '0.39.0',
    name: 'Back Through the Wringer',
    date: DateTime.utc(2026, 11, 14),
    headline: 'A way back to an earlier version when a new one misbehaves',
    changes: [
      'Each release now stays published. Settings, under Advanced, has Use '
          'an earlier version: pick one and the app reopens as that version '
          'and stays on it. A bar across the top says which version you are '
          'on and has Back to latest.',
      'The list starts filling from the next release, because builds before '
          'this one were never kept. It holds the newest version and the '
          'five before it.',
      'Going back changes the app, not your wardrobe. A version too old to '
          'read what a newer one has saved is greyed out, with the reason, '
          'so you cannot open your data in something that would mangle it.',
      'The server keeps answering every version on that list, and its tests '
          'now replay what each of them sends to make sure of it.',
      'If a release is bad for everyone, the whole site can be put back to '
          'an earlier version from GitHub, and it stays there until a newer '
          'release is merged.',
    ],
  ),
  Release(
    version: '0.38.0',
    name: 'Clean Cut',
    date: DateTime.utc(2026, 11, 13),
    headline: 'Cutouts that find the garment, not just the background',
    changes: [
      'Cutting a garment out of its photo was hit and miss. The old way '
          'looked at the colour round the edge of the photo and removed '
          'whatever matched, so a shadow or a crease left a ragged shape '
          'with a pale fringe, and a board lying on carpet got no cutout at '
          'all. The server now uses a small model that finds the garment by '
          'its shape, then trims and recolours the edge so no fringe is '
          'left on a dark tile.',
      'Settings has a Cutouts group with Redo cutouts. It goes through the '
          'garments you already have and cuts each again from its stored '
          'photo, one at a time, with progress, and you can stop it. A '
          'cutout is only replaced when the new one is sound. Garments '
          'added from a photo of you are left alone, and so is any cutout '
          'you tidy by hand from now on. One you tidied by hand before this '
          'version is not marked as yours, so it would be redone.',
      'Clean up on a garment\'s page uses the better cutter too. If the '
          'model cannot be used on a photo the old method still runs, and '
          'it copes better than it did with a board on carpet.',
      'It is a small model, chosen to fit the free server. Thin straps, '
          'lace and white on white are still the hard cases, and a photo '
          'where the garment fills the frame cuts best. Cutouts have their '
          'own limit on the server, 12 a minute, so redoing a wardrobe '
          'does not use up your scans.',
    ],
  ),
  Release(
    version: '0.37.0',
    name: 'Off the Rack',
    date: DateTime.utc(2026, 11, 13),
    headline: 'Add clothes from a photo of you wearing them',
    changes: [
      'Add has a new way in: From a photo of me. Choose photos of yourself '
          'from your library, or take one, and the app finds each thing you '
          'are wearing, top, trousers, shoes, hat, glasses and the rest, and '
          'shows each as its own picture, already named. Tick the ones to '
          'keep. Things you already own are shown but left unticked.',
      'Each picture is cut from your real photo, so it shows the garment as '
          'you wore it, creases and all, and something under a jacket comes '
          'out partial. It is not a drawn catalog picture. Where the outline '
          'could not be found the picture keeps some background and says so. '
          'A cutout that missed part of the garment can be fixed by hand: '
          'the editor can now paint back what was cut off.',
      'The photo of you is kept as the garment\'s Worn photo, stored once '
          'however many garments came from it, and removed when the last of '
          'them is deleted. Nothing outside each garment is left hidden in '
          'its cutout. The photo goes to the server to be read, as every '
          'scan does, and these photos include you, not only your clothes.',
      'Worn today has From a photo. Take a mirror photo and it works out '
          'which of your clothes you have on, for you to confirm before '
          'anything is logged. A match it is unsure of is never ticked for '
          'you, and something it does not recognise can be added to your '
          'wardrobe from the same photo.',
      'Care labels cannot be read from a photo of you wearing something, so '
          'these garments ask for their label to be scanned, as usual. Each '
          'photo is one request to the free AI service, so a large batch is '
          'worked through steadily, not all at once.',
    ],
  ),
  Release(
    version: '0.36.0',
    name: 'Tumble Dry Forecast',
    date: DateTime.utc(2026, 11, 12),
    headline:
        'Outfit ideas that know the weather, and a calendar of what '
        'you wore',
    changes: [
      'Outfit ideas now dress for the day. Type your city in Settings, '
          'under Weather, and the top of Ideas shows today\'s forecast: the '
          'range, what it feels like, and whether rain is coming. The ideas '
          'follow it: a layer when it is cool, short sleeves when it is hot, '
          'closed shoes and a jacket for rain, and each card says why. If '
          'something is missing it says so, such as no waterproof layer. '
          'Ignore the weather shows the ideas as they were. Degrees follow '
          'your phone, Fahrenheit or Celsius, and you can switch. Only the '
          'city you search for and its coordinates go to the forecast '
          'service, Open-Meteo; nothing about your clothes does.',
      'More has a Calendar: a month of what you wore each day, in small '
          'pictures, with how many days you logged and the piece you wore '
          'most. Tap a day to see it large, open any piece, wear the same '
          'thing again today, or save it as an outfit.',
      'Things you have not worn in a year are gathered in one list, from '
          'Insights and from Sell. Each has Sell this, Keep, which hides it '
          'for six months, and Open. Occasion pieces such as a blazer, a '
          'dress or a tie are left out, since a year between wears is '
          'normal for them. It is an offer, not advice, and there are no '
          'notifications.',
      'In a listing you can now remove a photo, move it earlier or later, '
          'and choose which one is the cover. A photo that also belongs to '
          'a garment in your wardrobe stays with the garment.',
      'A listing can carry the shipping discount you choose to cover on '
          'Depop. It comes off what you get, in the listing, on its card and '
          'in the Sold total, and the listing warns you if fees and the '
          'discount together would leave you out of pocket.',
    ],
  ),
  Release(
    version: '0.35.0',
    name: 'Spare Set',
    date: DateTime.utc(2026, 11, 12),
    headline: 'Save your whole wardrobe to a file, and bring it back',
    changes: [
      'Settings has a new Backup group. Save a backup packs everything into '
          'one file you keep wherever you like: every garment, its photos '
          'and cut-outs, your wear and wash history, saved outfits, your '
          'listings and your machine and sorting choices. Until now the '
          'wardrobe lived only on this phone, and clearing the browser\'s '
          'data or losing the phone lost it.',
      'Restore from a backup checks the whole file before it changes '
          'anything, then shows what is in it and when it was made. Merge '
          'adds what is missing and keeps the newer copy of anything in both '
          'places, and never deletes. Replace everything asks a second time '
          'and says how much would go. A file that is damaged, or made by a '
          'newer version of the app, is refused and nothing is touched.',
      'Settings says when you last saved a backup, and mentions it quietly '
          'if you never have, or if it is over a month old and you have '
          'added clothes since. The backup leaves out the sync token and the '
          'server address, because it is a file people email to themselves.',
      'The server now limits how often one network can ask it for AI work: '
          '20 requests a minute and 200 a day, and 1,000 a day for everyone '
          'together. Its address is public, and this stops a stranger who '
          'finds it from using up the free allowances. If you ever reach '
          'the limit the app says how long to wait.',
    ],
  ),
  Release(
    version: '0.34.0',
    name: 'Fold and Sold',
    date: DateTime.utc(2026, 10, 19),
    headline: 'A Sell tab that writes your Depop listing and prices it',
    changes: [
      'Sell is a new place on the bottom bar, in the seat Ask had. Ask has '
          'moved into More, first in the list, and an old link to it still '
          'opens it.',
      'Start a listing from photos or from a garment you own. A checklist '
          'asks for the cover, the back, the brand tag and the size label, '
          'with a line on why a buyer wants each, then any flaws and anything '
          'else, up to the eight photos Depop takes. Or tap Sell this on a '
          'garment, or Choose from my wardrobe, which shows what you have '
          'worn least first. A garment brings its brand, size, fabric and '
          'colours with it, and a Depop condition is suggested from how often '
          'it has been worn, with the reason. If the server cannot read the '
          'photos you can try again or write the listing yourself, and the '
          'photos you took are kept.',
      'The listing is laid out like Depop\'s form, with the description ready '
          'to paste and the same counters Depop shows: characters out of '
          '1,000 and hashtags out of 5. It always owns up to flaws and never '
          'says there are none. Nothing is posted for you, because Depop has '
          'no way to be told to: you copy it in.',
      'It looks up a price. Look up prices searches Depop and the shops that '
          'sell it new, and lists each match with its price, whether it sold '
          'or is still for sale, whether it is the same item or a similar '
          'one, and a link to check. A suggested price follows, with the '
          'reasons, and what you would get after Depop\'s fees: \$30 leaves '
          '\$28.56. Links that search Depop, eBay\'s sold listings and Google '
          'Shopping are always there, and you can type in prices you found '
          'yourself.',
      'Live prices need a free search key on the server (tavily.com, no card, '
          '1,000 searches a month, which is about 500 listings). Until it is '
          'set you get the links to check yourself, and everything else '
          'works.',
      'Your listings are kept as Drafts, Listed and Sold, each with its price '
          'and what is left after fees. One that has been up for two weeks '
          'says so on its card, with the advice to drop the price a little or '
          'relist it so it shows as new. Sold shows a running total. When '
          'something sells, say what for, and Mark the garment as sold takes '
          'it out of your wardrobe in one tap and keeps it in its history. '
          'Listings stay on the phone and are not synced.',
    ],
  ),
  Release(
    version: '0.33.0',
    name: 'Spot Check',
    date: DateTime.utc(2026, 10, 16),
    headline: 'Tap a garment\'s picture to see it large',
    changes: [
      'The pictures were too small to tell two greys apart, and tapping them '
          'did nothing. Now tapping a garment\'s picture in a load, in the '
          'Basket, Washing and Drying lists, or the big one at the top of its '
          'page opens it full screen. Pinch or double-tap to zoom in, and '
          'swipe to its other photos, each labelled Front, Back, Care label '
          'and so on.',
      'It shows the photo you actually took rather than the cut-out, so you '
          'can see what you are holding. A garment with no photo shows its '
          'silhouette and says so.',
      'Where a tap already did something, the picture enlarges with a '
          'long-press instead and the tap is unchanged: the pieces of an '
          'outfit, saved outfits and packing lists still open the garment, '
          'and the pictures on "What did you wear today?" still pick it.',
      'Opened from somewhere else, the picture has an Open garment button '
          'that takes you to its page.',
    ],
  ),
  Release(
    version: '0.32.1',
    name: 'Tuck In',
    date: DateTime.utc(2026, 10, 16),
    headline: 'The bottom bar no longer sits in the phone\'s corners',
    changes: [
      'On an iPhone, with the app added to the home screen, the bottom bar\'s '
          'first and last labels sat in the screen\'s rounded corners and '
          'over the home indicator, so they looked slightly cut off. The bar '
          'now leaves room for them, and so does the Add button above it. '
          'A browser tab, and an iPhone with a home button, are unchanged.',
    ],
  ),
  Release(
    version: '0.32.0',
    name: 'Rinse and Repeat',
    date: DateTime.utc(2026, 10, 16),
    headline: 'A fresh, lighter look across the whole app',
    changes: [
      'The app looks new, in Light, Dark and AMOLED: soft rounded cards '
          'instead of outlines (AMOLED keeps a thin line, since there is '
          'nothing else to show an edge on black), rounded type, and pill '
          'buttons and chips. A few small things moved with it: Laundry '
          'stages read "Basket 4" rather than "Basket (4)", Insights '
          'headings are no longer in capitals, and a garment\'s name is now '
          'a big heading under its picture instead of in the top bar.',
      'A garment with no photo shows a little silhouette of what it is — a '
          'jumper, trousers, a sock — in its own colour, instead of a plain '
          'disc. Pictures sit on the same quiet tile as everything else; '
          'only a garment that would be hard to see on it, a black sock or '
          'a white tee, gets a slightly tinted one.',
      'Care instructions now come with the washing symbols beside the words: '
          'on the garment page, on each load, and when you review a scan. '
          'Tumble drying shows one, two or three dots for low, medium and '
          'high heat. A symbol is left out when there is none for that '
          'instruction, so the words are always the whole answer.',
      'Laundry has colours of its own. Basket is amber, Washing is blue and '
          'Drying is green, so you can tell which stage you are in at a '
          'glance. With larger text the three stages scroll sideways rather '
          'than cutting their names short (the open one scrolls into view), a '
          'load\'s settings put each label above its value instead of breaking '
          'it in half, and the bottom bar\'s names no longer split in two.',
      'The last row of the Wardrobe no longer hides behind the Add button, and '
          'a row of quick filters sits above it: All, Tops, Bottoms, '
          'Outerwear and Needs a label.',
      'Settings and the scan screens were tidied, so buttons, headings, '
          'chips and switches look the same wherever you meet them, and '
          'links are a little darker in Light so they are easier to read.',
    ],
  ),
  Release(
    version: '0.31.0',
    name: 'Quick Cycle',
    date: DateTime.utc(2026, 10, 15),
    headline:
        'A bottom bar, Laundry in three stages, one Outfits, tidier Settings',
    changes: [
      'The menu is gone. Wardrobe, Laundry, Outfits, Ask and More are along '
          'the bottom of the screen, and each keeps its place: leave Laundry '
          'halfway through "What did you wear today?", come back, and you are '
          'still there. Tap the one you are in to start it over. Back goes '
          'where you were, then to the Wardrobe, then out of the app. '
          'Packing, Insights and Settings are under More.',
      'Laundry is three stages that fit a phone — Basket, Washing, Drying. '
          'The Clean tab, which was the Wardrobe again, is gone, and '
          '"Photograph a pile" moved into the Basket from the Wardrobe, where '
          'the washing is.',
      'Outfits is two tabs, Ideas and Saved. One occasion picks both the '
          'outfits built from your wardrobe and the stylist\'s ideas, in '
          'sections of their own, and every card says which it is: "From your '
          'wardrobe" or "Stylist idea". The stylist is still asked only when '
          'you ask. Saved outfits keep their wear counts.',
      'Settings is in groups — Appearance, Washing and drying, Reminders, '
          'Sync, Advanced, About — and each row says what it is set to. The '
          'long explanations are behind an info button instead of between the '
          'rows, and the server address is folded under Advanced.',
    ],
  ),
  Release(
    version: '0.30.1',
    name: 'Shrink to Fit',
    date: DateTime.utc(2026, 10, 15),
    headline: 'Photos keep their shape, Back goes back, and a quicker start',
    changes: [
      'Photographs are no longer stretched. A tall or wide picture was '
          'squashed into a square in the wardrobe, the baskets and the outfit '
          'cards; it now keeps its shape.',
      'Back goes back. Open a garment from the laundry, or a stain from a '
          'garment, and Back — the arrow, or the Android gesture — returns to '
          'where you were, not to the wardrobe or out of the app. '
          '"What did you wear today?" has a back arrow, and the evening '
          'reminder still opens it, with the laundry behind it.',
      'The app starts faster. It no longer reads a large time zone table '
          'before the first screen, for the sake of one reminder.',
      'Pictures of clothes you are not looking at are let go of instead of '
          'being kept until you close the app, so a big wardrobe no longer '
          'grows the app\'s memory as you scroll.',
    ],
  ),
  Release(
    version: '0.30.0',
    name: 'Darks Only',
    date: DateTime.utc(2026, 10, 15),
    headline: 'Choose how the app looks: light, dark, or true black',
    changes: [
      'New in Settings: Appearance. Match phone, Light, Dark or AMOLED — tap '
          'one and the whole app changes there and then, with no restart.',
      'Match phone is where it starts, so nothing is different until you '
          'choose. The app has always followed your phone\'s light or dark '
          'setting, and it still does.',
      'AMOLED is dark on true black. On an OLED screen a black pixel is simply '
          'switched off, which is easier on the eyes in a dark utility room '
          'and lighter on the battery. Cards keep a thin outline in place of '
          'a lighter fill, and your garments sit on a backdrop that stands '
          'out from the black.',
      'In a browser, the page opens in the colours you chose with no flash '
          'of the wrong ones first, and the browser\'s bar matches.',
    ],
  ),
  Release(
    version: '0.29.1',
    name: 'Spot Treatment',
    date: DateTime.utc(2026, 9, 23),
    headline: 'Six repairs from a second read of the code',
    changes: [
      'The first sync after the server has been asleep no longer fails. It '
          'gave up after thirty seconds, and a sleeping free-tier server can '
          'take most of a minute to wake — so it only worked on the second '
          'tap. It now waits, and says why it is taking a while.',
      'Your sync token is never sent unencrypted. The app refuses to sync '
          'to a plain http:// address unless it is this device or your own '
          'home network, and says so, instead of putting the only key to your '
          'wardrobe on the wire in the clear.',
      'The evening reminder has a proper icon on Android — a coat hanger — '
          'instead of what would have shown as a white square, and a release '
          'build keeps it.',
      'After a sync, "received" counts only what actually changed here. It '
          'used to count your own last upload coming back, so sending a '
          'thousand changes was followed by "1000 received".',
      'A garment deleted on another phone can no longer be edited through a '
          'link to its stain, care-label or photo screens. They say it no '
          'longer exists, as its main screen already did.',
      'With two loads in the basket, starting one no longer resets the other '
          'one\'s "Ran it on …" tick.',
    ],
  ),
  Release(
    version: '0.29.0',
    name: 'Lights Out',
    date: DateTime.utc(2026, 9, 16),
    headline: 'A reminder each evening: "What did you wear today?"',
    changes: [
      'New in Settings: an evening reminder. Turn it on and a notification '
          'arrives at a time you choose — half past eight unless you say '
          'otherwise — asking what you wore today. Tap it and the three-tap '
          'screen is already open.',
      'It keeps coming whether or not you open the app, because the phone '
          'runs it, not the app. Turn it off in the same place.',
      'Phone app only. A browser cannot schedule a notification for later, '
          'so the web version says so instead of offering a switch that '
          'would do nothing.',
    ],
  ),
  Release(
    version: '0.28.0',
    name: 'Lint Trap',
    date: DateTime.utc(2026, 9, 16),
    headline: 'The audit release: twelve things found, twelve fixed',
    changes: [
      'When the pile scan half-recognises a garment it now asks — "Is this '
          'your navy hoodie?" — with the likeliest matches as buttons. One '
          'tap brings that garment\'s real care label into the plan instead '
          'of a guess the sorter would not place. Before, the question was '
          'never put, and the garment landed in "Left out".',
      'Deleting a garment now reaches your other devices, and survives a '
          'reinstall. A hidden marker stays behind so the deletion itself can '
          'sync, and a wear logged elsewhere afterwards no longer brings the '
          'garment back.',
      'Sync no longer skips changes another device made while this one was '
          'mid-sync. The bookmark is now the server\'s clock at the pull, not '
          'at the push, which closed a small window where such changes were '
          'never fetched again.',
      'A first sync of a large wardrobe works. Changes go up in batches '
          'under the server\'s limit rather than as one request that failed '
          'every time — and the message claiming it would sort itself out is '
          'gone.',
      'Sync gives up on a stalled connection after thirty seconds instead of '
          'sitting on "Syncing…" with its button disabled; a second tap while '
          'one is running does nothing rather than starting two; and an open '
          'garment screen refreshes after a sync.',
      '"Wearing this" on an outfit now also puts the garments in the basket, '
          'the same as "What did you wear today?" — so the app stops offering '
          'them, and does not log the same wear twice at the front door '
          'tonight.',
      'When the AI service is rate-limited — the free tier\'s ordinary state '
          '— the app says so and how long to wait, and a batch scan waits it '
          'out instead of failing every remaining garment. It used to say '
          '"The scan failed (429)".',
      'Starting a load asks whether you ran it on the recommended programme, '
          'ticked by default. The record used to say yes for every load, '
          'including loads with no programme recommended at all.',
      'Searching the wardrobe for "100%" or "t_shirt" finds those rather '
          'than everything: % and _ are no longer wildcards.',
      'Deleted garments no longer offer their brand in the filter sheet, and '
          'the server no longer remembers every brand it has ever seen '
          'forever.',
    ],
  ),
  Release(
    version: '0.27.0',
    name: 'Coming Home',
    date: DateTime.utc(2026, 9, 11),
    headline: 'Say what you wore in three taps, no photo',
    changes: [
      'New at the top of the basket: "What did you wear today?". Tap the '
          'garments you had on and they are logged as worn and moved to the '
          'basket in one go. No photograph — they are already in your '
          'wardrobe.',
      'The list puts the likely answers first, so the ones you want are '
          'usually on screen before any scrolling: what you wore recently, '
          'what is due a wash, and what you wear most.',
      'Tap one and the list reorders around it — the things you usually wear '
          'with it come to the top, and say so. Pick your work trousers and '
          'the shirt that goes with them is right there.',
      'It logs the wear as well as moving the garment, which is the half you '
          'cannot see: cost per wear, "never worn", and the suggestions all '
          'rest on that record.',
    ],
  ),
  Release(
    version: '0.26.0',
    name: 'Armfuls',
    date: DateTime.utc(2026, 9, 11),
    headline: 'Three faster ways to get a wardrobe recorded',
    changes: [
      'New: "A few at once". Lay some garments out on a bed so none of them '
          'overlaps, take one photo, and get a garment for each — with its '
          'own picture cut out of the shot. An armful at a time instead of '
          'one at a time.',
      'Anything it finds that is already in your wardrobe is shown but left '
          'unticked, so photographing a drawer you half-did last week does '
          'not give you two of everything.',
      'Adding several garments now has "One photo per garment". Shoot, shoot, '
          'shoot — no tap in between, no back, no care label. For getting a '
          'whole wardrobe in rather than adding one shirt properly.',
      'And you can import photos straight from your camera roll, one garment '
          'each. Photograph everything with your phone\'s own camera, which '
          'is faster than any in-app one, then hand the lot over in a single '
          'tap.',
      'All three skip the care label on purpose. Insights already tells you '
          'which garments still want one, and "No label? Tell it" is there '
          'for the rest.',
    ],
  ),
  Release(
    version: '0.25.2',
    name: 'Name Dropping',
    date: DateTime.utc(2026, 8, 27),
    headline: 'A scan can no longer name a garment with an essay',
    changes: [
      'A scanned garment came back named with its real name followed by four '
          'hundred characters of the model talking to itself. It filled the '
          'review screen and pushed the type, fabric and colour off the '
          'bottom.',
      'Names, brands, printed slogans and countries are now kept to a '
          'sensible length before they reach you. The front of a runaway is '
          'the real answer, so it is trimmed at a word rather than thrown '
          'away — you keep the garment and the name it should have had.',
      'The review screen also holds the name to two lines, so nothing '
          'upstream can take the screen from the readings again.',
    ],
  ),
  Release(
    version: '0.25.1',
    name: 'Full Cycle',
    date: DateTime.utc(2026, 8, 27),
    headline: 'Answers in Ask no longer stop mid-sentence',
    changes: [
      'Ask was cutting its answers off partway through — "a plain triangle '
          'means you can" and then nothing. Fixed.',
      'The cause was a limit meant to keep answers short. It turns out to '
          'cover the model thinking as well as the answer it writes, so a '
          'tight limit did not make answers shorter, it made them stop '
          'halfway. Keeping them brief is the question\'s job, not a counter.',
      'If an answer ever does get cut off, you now get an error you can '
          'retry rather than the half of it that arrived. Half an answer '
          'about laundry is worse than none — the word after "you can" is '
          'sometimes "not".',
    ],
  ),
  Release(
    version: '0.25.0',
    name: 'Ask Me Anything',
    date: DateTime.utc(2026, 8, 27),
    headline: 'Ask the app a question and get an answer',
    changes: [
      'New in the menu: Ask. For the questions no screen anticipates — what '
          'the triangle with two lines means, whether a jumper that says 30° '
          'is safe at 40°, how much detergent for half a drum.',
      'It knows what is in your wardrobe, so you can ask about a garment by '
          'name: "can I tumble dry the navy jumper?" works without explaining '
          'what the navy jumper is.',
      'It knows the difference between a care label it read and care it '
          'worked out from the fabric, and it says which. Being told a guess '
          'as though it were the manufacturer\'s instruction is the one way '
          'this could cost you a garment.',
      'It can only answer. It cannot add a garment, start a wash, or change a '
          'care label — an assistant that acted on a misread question would be '
          'a much worse thing to have.',
      'The conversation is kept while the app is open and is gone when you '
          'close it. Nothing you ask is stored, on the phone or on the server.',
    ],
  ),
  Release(
    version: '0.24.0',
    name: 'Lost and Found',
    date: DateTime.utc(2026, 8, 27),
    headline: 'When a garment will not scan, you get its picture back',
    changes: [
      'Adding several garments at once: anything that could not be read now '
          'shows the photo you took of it. A pile of forty is not something '
          'you can search by number, and "Garment 12 could not be read" named '
          'a thing you could not point at.',
      'The count moved to the top, above the Save button. It used to sit '
          'under every garment that worked, which in a batch of forty meant '
          'you saved and put the phone down without ever seeing it.',
      'Care labels too. If the tag photo did not come out the garment is '
          'still saved — its washing is a guess, as before — but you now see '
          'the picture of the label that failed, so you know which tag to go '
          'back to.',
      'If none of them could be read, the screen shows all the photos rather '
          'than one apology. That is the moment you need them most.',
    ],
  ),
  Release(
    version: '0.23.0',
    name: 'Separate Ways',
    date: DateTime.utc(2026, 8, 27),
    headline: 'Wash each colour on its own, if that is what you want',
    changes: [
      'New in Settings: wash each colour separately. The app used to put '
          'colours that do not conflict in the same drum — lights with brights '
          '— because that is fewer, fuller loads. Turn this on and each colour '
          'washes on its own.',
      'It sits next to the drying split, under "Washing and drying", and the '
          'two combine: wash and dry together, wash together and dry apart, '
          'wash apart and dry together, or keep everything separate. Settings '
          'says in one line which of the four you have picked.',
      'Neither setting can put two things in the same load that the app kept '
          'apart. They only ever separate further — anything held back for a '
          'dye run or a delicate stays held back whatever you choose.',
    ],
  ),
  Release(
    version: '0.22.0',
    name: 'Hang It Up',
    date: DateTime.utc(2026, 8, 21),
    headline: 'Tell it how to wash something, and split a load for drying',
    changes: [
      'New on any garment the app is still guessing about: "No label? Tell '
          'it". For a tag that has worn away, been cut out, or was never '
          'there. Set only what you know — cold wash, no tumble dry — and the '
          'app keeps working the rest out from the fabric.',
      'What you say is used instead of a scanned label, because an illegible '
          'or missing tag is exactly the case it is for. It stops asking you '
          'to scan that garment, and the wash plan follows what you said.',
      'New in Settings: split a load for drying. Clothes that wash together '
          'do not always dry together, and one hang-dry garment used to send '
          'the whole drum to the airer. Turn it on and the rest goes in the '
          'dryer, with the load telling you which garments go where.',
      'Off by default, so nothing changes unless you ask. The load still '
          'washes as one either way — only the drying splits.',
    ],
  ),
  Release(
    version: '0.21.0',
    name: 'Full Disclosure',
    date: DateTime.utc(2026, 8, 21),
    headline: 'What your clothes are made of, and where they came from',
    changes: [
      'Scanning a care label now shows what the garment is made of. Most '
          'labels print the fibre content and the app has always taken it — it '
          'just never said so, which left no way to tell whether it had been '
          'captured. If the label does not state one, it says that rather than '
          'showing nothing.',
      'Where a garment was made is kept too. It shows on the item, you can '
          'filter by it, and there is a new "Where it was made" sort. Insights '
          'has a section for it that counts only the garments whose label '
          'actually said, and tells you how many have none on record.',
      'The country is kept exactly as printed and never translated, so a tag '
          'reading "Fabriqué en Tunisie" stays that way.',
      'Fixed: a label printing SPANDEX showed up as "Elastane". Same fibre, '
          'two names, and the reading was right — but the word on screen was '
          'not the word on your tag. The app says spandex and rayon now, '
          'matching American labels and the American English it writes '
          'everywhere else, and the label screen names the alternative so a '
          'European tag is not mistaken for a misread.',
    ],
  ),
  Release(
    version: '0.20.0',
    name: 'Picture This',
    date: DateTime.utc(2026, 8, 21),
    headline: 'The loads to run show the clothes, not just their names',
    changes: [
      'Each load now lists its garments with their pictures. Sorting a basket '
          'meant reading "heathered dark grey activewear pants", scrolling '
          'past the card to the list underneath to see which pair that was, '
          'and scrolling back up — once per garment.',
      'The same card is used after photographing a pile, so that got the '
          'pictures too.',
    ],
  ),
  Release(
    version: '0.19.0',
    name: 'Close Crop',
    date: DateTime.utc(2026, 8, 21),
    headline: 'Frame a photo on the garment before it is read',
    changes: [
      'Tap any photo while you are adding a garment and drag the corners in '
          'so the garment fills the frame. Works when adding one garment or a '
          'whole pile.',
      'This is the fix for a bad cutout rather than a tidier picture. The '
          'background is worked out from the colours at the edges of the '
          'photo, so a shot with half a patterned duvet in it gives the app '
          'the wrong idea about what the background even is. Crop that away '
          'and it is being asked a much easier question.',
      'It also helps the app identify the garment, for the plainer reason '
          'that half a bedroom in shot is half a bedroom it has to ignore.',
      'Nothing is cropped unless you drag something, and Reset puts the frame '
          'back. A cropped photo is still a photo of the same size on your '
          'phone bill — it is saved as a JPEG rather than being blown up into '
          'something several times larger.',
    ],
  ),
  Release(
    version: '0.18.1',
    name: 'Button Up',
    date: DateTime.utc(2026, 8, 17),
    headline: 'The add buttons say what they do',
    changes: [
      'Fixed: the new "add several garments" button showed up blank in the '
          'corner of the wardrobe, under a second round button that was not '
          'much clearer. Neither said what it did without holding it down.',
      'There is one add button now. Tap it and it asks whether you are adding '
          'one garment or a pile, in words, with a line about what each is '
          'for. Both flows are unchanged.',
    ],
  ),
  Release(
    version: '0.18.0',
    name: 'Whole Load',
    date: DateTime.utc(2026, 8, 16),
    headline: 'Photograph a whole pile, then submit it in one go',
    changes: [
      'New on the wardrobe: Add several garments. Photograph one, tap "Next '
          'garment", photograph the next, and keep going through the pile. '
          'Nothing is sent while you work, so there is no waiting between '
          'garments.',
      'Submit the lot and put the phone down. It works through them one at a '
          'time and tells you how far it has got — "9 of 40" — rather than '
          'spinning at you.',
      'Photograph each garment\'s care label along with it and both are read '
          'together, so a whole wardrobe arrives with real washing '
          'instructions rather than guesses.',
      'You still see everything before it is saved, but once for the whole '
          'batch instead of once per garment. All ticked to start with: untick '
          'anything you do not want, fix a name that came out wrong, then save '
          'them all.',
      'One garment failing does not lose the rest. The ones that could not be '
          'read are listed by number so you know exactly which few to do '
          'again.',
    ],
  ),
  Release(
    version: '0.17.0',
    name: 'One Trip',
    date: DateTime.utc(2026, 8, 16),
    headline: 'Photograph the care label with the garment',
    changes: [
      'Photograph the care label while you are adding a garment and mark it '
          '"Care label" — it is read in the same pass. No more saving the '
          'garment, opening it again, and starting a second scanner for a tag '
          'sewn into the thing you were already holding.',
      'What the label says wins over what the fabric suggested, so the '
          'washing comes from the manufacturer rather than a guess. The '
          'review screen says which of the two you are looking at.',
      'A label that comes out blurred no longer costs you the garment. It is '
          'identified and saved as usual, the screen says the label could not '
          'be read, and you can scan it again whenever you like.',
      'Scanning a label on its own from the item screen still works exactly '
          'as before.',
    ],
  ),
  Release(
    version: '0.16.0',
    name: 'Something Blue',
    date: DateTime.utc(2026, 8, 16),
    headline: 'It can tell you what you are missing',
    changes: [
      'Tick "Also say what I am missing" before asking the Stylist for ideas, '
          'and it will name pieces you do not own that would go with the '
          'clothes you do — the dark blue jeans your light graphic tee has '
          'been asking for.',
      'Every suggestion says which of your clothes it goes with, by name, and '
          'why. A piece with nothing of yours to wear it with is dropped, '
          'because that is a shopping list rather than advice.',
      'It will not suggest something already hanging up. If it names a colour '
          'you have in that garment already, the suggestion is dropped before '
          'you see it.',
      'No brands, no shops, no prices, and no links. It describes the garment '
          'and stops there — where to find one, or whether to bother, is not '
          'the app\'s business.',
      'Off unless you ask. The Stylist works exactly as it did if you leave '
          'the box alone.',
    ],
  ),
  Release(
    version: '0.15.0',
    name: 'Wear and Tear',
    date: DateTime.utc(2026, 8, 16),
    headline: 'Photograph a garment to check it for wear',
    changes: [
      'New under the three dots on any garment: Check for wear. Photograph '
          'the places things actually wear — cuffs, elbows, underarms, the '
          'seat — and it tells you what it can see.',
      'Nothing is recorded until you say so. Each thing it finds is a '
          'separate question with its own yes and no, and it tells you where '
          'to look so you can check it against the garment in your hand.',
      'When accepting something would change how the garment is washed, it '
          'says so before you tap, not after.',
      '"Nothing to report" is the usual answer and it says that plainly. If '
          'it saw something it was not sure enough about, it tells you that '
          'too rather than pretending it saw nothing.',
      'Reporting wear by hand still works exactly as before. This is the '
          'quick way, not the replacement.',
    ],
  ),
  Release(
    version: '0.14.0',
    name: 'Second Opinion',
    date: DateTime.utc(2026, 8, 16),
    headline: 'Ask for outfit ideas',
    changes: [
      'A new Stylist tab on Outfits. It reads what your wardrobe is made of '
          'and suggests things to wear, noticing what the app never could: '
          'pattern against pattern, proportion, how dressy something reads.',
      'It tells you why, in its own words, so you can disagree with it. This '
          'is taste rather than arithmetic, and the Suggested tab beside it '
          'still works the way it always did.',
      'Add a note first if today is unusual — "it will be cold", "I am '
          'meeting a client".',
      'It only ever suggests clothes you own and could actually put on this '
          'morning. Anything it names that is in the wash, or that it made '
          'up, is dropped before you see it, and the tab says how many.',
      'Nothing happens until you ask. Your photographs are never sent — only '
          'the facts already on each garment.',
    ],
  ),
  Release(
    version: '0.13.0',
    name: 'Sock Drawer',
    date: DateTime.utc(2026, 8, 16),
    headline: 'Identical garments share a row',
    changes: [
      'Six identical socks are one row now, not six — they were crowding out '
          'the garment you were actually looking for. Tap to open the group '
          'up, tap again for one of them.',
      'The count still says six, because six is what you own. Picking a group '
          'picks every copy, so sending them to the wash does not leave five '
          'in the drawer.',
      'Only garments the app is genuinely sure are the same get collapsed: '
          'same type, brand, size, fabric and colour. Two things it knows '
          'little about are not thereby the same thing.',
      'Not what you want? Turn it off under the three dots in the wardrobe.',
    ],
  ),
  Release(
    version: '0.12.1',
    name: 'Spot Clean',
    date: DateTime.utc(2026, 8, 15),
    headline: 'Two fixes from the first day of Second Rinse',
    changes: [
      'Fixed: tidying a cutout saved correctly, but the garment page kept '
          'showing the old picture until you restarted the app. The edit was '
          'never lost — only the picture was stale.',
      'Take a garment back out of any laundry pile. Something dropped in the '
          'basket by mistake had no way out at all, and a jumper that came out '
          'of the dryer still damp can now go back in the basket.',
    ],
  ),
  Release(
    version: '0.12.0',
    name: 'Second Rinse',
    date: DateTime.utc(2026, 8, 15),
    headline: 'Scanning a label again adds to it',
    changes: [
      'When you tidy a cutout by hand, you can now hand it back to the app to '
          'finish the edges. It can only take more away, never put back what '
          'you removed, and if its answer would wipe out most of the garment '
          'it is refused and your own tidying is kept.',
      'Scanning a care label a second time no longer throws away the first '
          'reading. Anything the new photo shows wins; anything it does not '
          'show is kept from before — so photographing the back of a tag weeks '
          'later no longer loses the wash symbols off the front.',
      'It tells you which parts were kept rather than freshly read, and offers '
          'to use only the new scan if the old one had it wrong.',
      'A merged label is only as trusted as the weaker of the two readings, '
          'since some of what it says came from the older one.',
    ],
  ),
  Release(
    version: '0.11.0',
    name: 'The Full Monty',
    date: DateTime.utc(2026, 8, 15),
    headline: 'Photograph the back too',
    changes: [
      'Fixed: long garment names were cut off at the top of their own page. '
          '"Black koi graphic tee" became "Black koi graphic t…", losing the '
          'word that told it apart from every other black tee. The name now '
          'wraps instead, and gets more room when your text size is larger.',
      'Take as many photos of a garment as it needs before it is identified. A '
          'plain navy tee and one with a big print across the back look the '
          'same from the front — to you and to the app — so now you can turn '
          'it around first.',
      'Say what each photo shows: front, back, a detail, a logo, a brand tag. '
          'It guesses front then back then detail, and you can change any of '
          'them with a tap.',
      'The print on the back now feeds into the name and description, so two '
          'similar shirts are easier to tell apart in your wardrobe.',
      'Fixed: a fourth photo used to overwrite the third instead of being '
          'saved beside it.',
    ],
  ),
  Release(
    version: '0.10.0',
    name: 'Both Sides Now',
    date: DateTime.utc(2026, 8, 15),
    headline: 'Care labels with two sides, in any language',
    changes: [
      'Take as many photos of a care label as it needs. Labels are often '
          'printed on both sides, or carry on onto a second tag behind the '
          'first — add each one and they are read together as a single label '
          'instead of one side quietly going missing.',
      'Nothing is read until you say so, so you can turn the label over first. '
          'A shot that came out blurred can be dropped without starting again.',
      'Labels in other languages now work properly. The wash symbols are the '
          'same in every country, so a French or Japanese label reads just as '
          'well as an English one — the app tells you which language it was, '
          'and shows the wording exactly as printed rather than translating it '
          'at you.',
    ],
  ),
  Release(
    version: '0.9.0',
    name: 'Spin Cycle',
    date: DateTime.utc(2026, 8, 14),
    headline: 'Stain advice appears as it is written',
    changes: [
      'Asking what to do about a spill no longer makes you wait for the whole '
          'answer. The first step shows up as soon as it is ready, and the '
          'rest fill in underneath — which matters, because the first step is '
          'the one to do first and stains do not wait.',
      'Every step is still checked against your garment before you see it. '
          'That happens step by step now rather than all at once, so nothing '
          'reaches the screen unchecked.',
      'If the connection drops halfway, it says so instead of showing you half '
          'a treatment as though it were the whole thing.',
    ],
  ),
  Release(
    version: '0.8.0',
    name: 'Basket Case',
    date: DateTime.utc(2026, 8, 14),
    headline: 'Three more ways into the wash',
    changes: [
      'Long press anything in the wardrobe to start picking clothes out, then '
          'tap the rest and send the lot to the basket in one go. A full '
          'basket one garment at a time was never going to happen.',
      'Reporting wear now offers to put the garment in the wash while you are '
          'there. Off unless you tick it — plenty of wear is spotted on a '
          'hanger.',
      'Photograph a pile and the garments it recognizes can go straight to the '
          'basket, so the plan is still there tomorrow when the machine is '
          'free. The ones it could not place are left alone.',
      'A garment with no color recorded now says so where it matters: the '
          'color row offers to set it, and the laundry section admits that '
          '"darks" was an assumption rather than a look at the garment.',
    ],
  ),
  Release(
    version: '0.7.0',
    name: 'Out, Damned Spot II',
    date: DateTime.utc(2026, 8, 13),
    headline: 'Ask what to do about a spill',
    changes: [
      'Pick a garment, say what was spilled on it — and add a photo if you are '
          'not sure what the mark is — and you get an ordered treatment, with '
          'the reason for each step.',
      'The advice is checked against that garment before you see it. A step '
          'the care label forbids is removed and the app says which '
          'instruction it broke, so a wool jumper is never told to take a hot '
          'bleach soak.',
      'When nothing is safe to try at home, it says so rather than inventing '
          'something gentler that will not work.',
      'Finishing a treatment records it in the garment history and puts it '
          'straight in the wash.',
      'The load it ends up in then tells you to check that mark before '
          'anything goes near heat — drying sets whatever did not come out.',
    ],
  ),
  Release(
    version: '0.6.0',
    name: 'Separation Anxiety',
    date: DateTime.utc(2026, 8, 12),
    headline: 'Four piles, and a plan for the dirty one',
    changes: [
      'Every garment is now in one of four piles — clean, to wash, washing or '
          'drying — and there is a Laundry screen to move things between them.',
      'The to-wash pile works out which clothes can go in together and which '
          'cannot, what temperature and cycle each load needs, and tells you '
          'why. Darks with darks, the new red tee on its own.',
      'Starting a load moves it into the machine and records the wash, so your '
          'garment history knows what it was actually washed at.',
    ],
  ),
  Release(
    version: '0.5.0',
    name: 'Color Run',
    date: DateTime.utc(2026, 8, 11),
    headline: 'Set the color yourself',
    changes: [
      'Edit an item and you can now say what color it actually is — pick from '
          'swatches or type a hex code. A camera reads navy as black under '
          'warm indoor light more often than it should, and the color decides '
          'which load the garment goes in.',
      'Name more than one and the first is the one it mostly is, which is what '
          'keeps a white tee with a navy print out of the whites.',
      'The app now writes in American English throughout. The u in colour ran '
          'in the wash.',
    ],
  ),
  Release(
    version: '0.4.0',
    name: 'Out, Damned Spot',
    date: DateTime.utc(2026, 8, 11),
    headline: 'Two ways to fix a bad cutout',
    changes: [
      'If the background removal took part of the garment with it, you can '
          'now tidy it with your finger. Remove rubs out what it left behind; '
          'Restore paints the garment back.',
      'If the photo itself was the problem, New photo takes another and works '
          'out what the garment is again. Anything you set by hand is kept, '
          'and your old photo is not thrown away.',
      'A scanned label that says "wash cold" now reads "Machine wash cold, up '
          'to 30°C" instead of dropping the word.',
      'Long fabric lists, care summaries and buttons no longer run off the '
          'edge of a narrow phone or at large text sizes.',
      'When something genuinely fails, screens say what could not be done '
          'instead of showing a raw error.',
    ],
  ),
  Release(
    version: '0.3.0',
    name: "Tag, You're It",
    date: DateTime.utc(2026, 8, 10),
    headline: 'Care labels are read in full',
    changes: [
      'Scanning a label now applies its dry-cleaning symbol, its warnings '
          '(including "do not iron the print") and the fabric printed on it — '
          'not just washing and drying.',
      'The scan reaches the item screen straight away instead of showing the '
          'old values until the app was reopened.',
      'The label photo is kept, so the instructions can be re-read without '
          'digging the garment back out.',
      'The prompt to scan a label goes away once a label has been scanned.',
    ],
  ),
  Release(
    version: '0.2.0',
    name: 'Know Your Dial',
    date: DateTime.utc(2026, 8, 8),
    headline: 'Your own machines, and getting updates',
    changes: [
      'Name your washer and dryer by brand and model, and the app names the '
          'program actually printed on your dial.',
      'Check for updates, in Settings, gets past a home-screen app that is '
          'showing an old version.',
      'The white strip above the app on iPhone is gone.',
    ],
  ),
  Release(
    version: '0.1.0',
    name: 'First Rinse',
    date: DateTime.utc(2026, 8, 7),
    headline: 'First version',
    changes: [
      'Photograph a garment to add it, photograph a pile to get a wash plan, '
          'and scan care labels to be sure rather than to guess.',
      'Outfits, packing lists, and what your wardrobe is actually costing you '
          'per wear.',
    ],
  ),
];

/// The notes, with everything but the newest entry folded away.
class PatchNotes extends StatelessWidget {
  const PatchNotes({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final [latest, ...earlier] = patchNotes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitleWithInfo(
          'What\'s new',
          style: groupHeadingStyle(context),
          info:
              'These notes come with the app, so this is the version you are '
              'running. If the newest date looks old, the update has not '
              'arrived yet.',
        ),
        const SizedBox(height: 4),
        _Entry(release: latest),
        if (earlier.isNotEmpty)
          Theme(
            // The default divider draws a line above and below every expansion
            // tile, which reads as a section break in the middle of one.
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              title: Text('Earlier changes', style: theme.textTheme.bodyMedium),
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final release in earlier) _Entry(release: release),
              ],
            ),
          ),
      ],
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({required this.release});

  final Release release;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wrapped rather than a Row: at a large text scale a version, a name
          // and a date side by side do not fit a narrow phone.
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                '${release.version} · ${release.name}',
                style: theme.textTheme.labelLarge,
              ),
              Text(
                release.formattedDate,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // The name is the memorable part and the headline is the useful one,
          // so both are kept: "the Separation Anxiety one" is how someone
          // refers to a release, and "four piles" is what it did.
          Text(release.headline, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 6),
          for (final change in release.changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: theme.textTheme.bodySmall),
                  // Unflexed, this is the classic overflow: a long sentence in
                  // a Row beside a bullet that has already taken its width.
                  Expanded(
                    child: Text(
                      change,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
