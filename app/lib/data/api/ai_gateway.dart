/// The backend client.
///
/// Implements [VisionPort], the core's own interface, so nothing downstream
/// knows a network is involved. Swapping this for an on-device pipeline later
/// is a change to one provider binding, not to any screen.
///
/// Deliberately thin: it uploads bytes and decodes the reply. Every decision
/// about which model to call, in what order, and whether the answer was already
/// known lives on the server, where it can be changed without shipping an app
/// update. That is the whole reason the pipeline is server-side.
library;

import '../cutout/on_device_cutout.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import 'chat_dto.dart';
import 'condition_dto.dart';
import 'scan_dto.dart';
import 'shop_dto.dart';
import 'stain_dto.dart';
import 'style_dto.dart';

/// A scan could not be completed.
///
/// Carries whether retrying is worth the user's time, because "no internet" and
/// "that photo is not a care label" need different words on screen.
class ScanFailure implements Exception {
  const ScanFailure(this.message, {this.isRetryable = true, this.retryAfter});

  final String message;
  final bool isRetryable;

  /// How long the server asked for before trying again, when it said.
  ///
  /// Set from a 429's `Retry-After`. The free tier meters by the minute, so
  /// a batch that hits the limit and sends the next photograph straight away
  /// hits it again; a caller that can wait should wait this long.
  final Duration? retryAfter;

  @override
  String toString() => message;
}

/// How long a request runs before it is worth saying the server is asleep.
///
/// A free-tier host stops itself when idle and takes tens of seconds to come
/// back. That is normal rather than broken, but a spinner cannot say so, and
/// a wait with no explanation reads as a hang. Past this point a screen should
/// say what is happening; before it, the request is simply in flight.
const wakingAfter = Duration(seconds: 8);

class AiGateway implements VisionPort {
  AiGateway({
    required this.baseUrl,
    http.Client? client,
    this.onDevice = const PlatformOnDeviceCutter(),
    this.serverChosen = true,
  }) : _client = client ?? http.Client();

  /// Makes cutouts on the phone where it can, before the server is asked.
  /// See `on_device_cutout.dart`.
  final OnDeviceCutter onDevice;

  /// Where the M2 server lives, e.g. `http://localhost:8000`.
  final Uri baseUrl;
  final http.Client _client;

  /// False while [baseUrl] is only the default guess and nobody has said where
  /// the server is. It changes what a failure to connect says, and nothing else.
  final bool serverChosen;

  /// No connection was made. When there is no server to connect to, that is the
  /// news: a refused connection to `localhost` tells somebody holding a phone
  /// nothing, and sounds like a fault in something they never set up.
  ScanFailure _unreachable(Object error) => ScanFailure(
    serverChosen
        ? 'Could not reach the server. $error'
        : 'No server is set up yet. Reading photographs and asking for advice '
              'need one. Add its address in Settings, under Advanced, or link '
              'this device to one that already has it.',
  );

  /// Diagnostics from the most recent scan.
  ///
  /// Kept here rather than returned alongside each result so the [VisionPort]
  /// signature stays the core's, unpolluted by transport concerns. The scan
  /// screen reads it to show that an answer came from memory in 4 ms rather
  /// than from a model call.
  ScanDiagnostics? lastDiagnostics;

  @override
  Future<GarmentScanResult> scanGarment(List<ScanImage> images) async {
    if (images.isEmpty) {
      throw const ScanFailure(
        'No photograph was provided.',
        isRetryable: false,
      );
    }
    final json = await _post(
      'scan/garment',
      files: [for (final image in images) ('images', image)],
    );
    return garmentResultFromJson(json);
  }

  @override
  Future<CareTagScanResult> scanCareTag(List<ScanImage> images) async {
    if (images.isEmpty) {
      throw const ScanFailure(
        'No photograph of the label was provided.',
        isRetryable: false,
      );
    }
    final json = await _post(
      'scan/care-tag',
      files: [for (final image in images) ('images', image)],
    );
    return careTagResultFromJson(json);
  }

  @override
  Future<PileScanResult> scanPile(ScanImage image) async {
    final json = await _post('scan/pile', files: [('image', image)]);
    return pileResultFromJson(json);
  }

  /// Finds what a person is wearing in a photo, with a picture of each.
  ///
  /// The garment facts inside each detection use the same decoder as a garment
  /// scan: one copy of "what a scan says" is the point, and the core's worn
  /// decoder takes it as an argument for that reason.
  @override
  Future<WornScanResult> scanWorn(ScanImage image) async {
    final json = await _post('scan/worn', files: [('image', image)]);
    return wornScanResultFromJson(json, decodeScan: garmentResultFromJson);
  }

  /// Reads the garment a shop's page is selling, or null when it cannot.
  ///
  /// The page is fetched by the server's search service, not from here: a
  /// browser is not allowed to read another site's pages, and a phone would
  /// be shown a cookie notice.
  Future<ShopReading?> readShopPage(Uri link) async => shopReadingFromJson(
    await _postJson('shop/read', {'url': link.toString()}),
  );

  /// Identifies a washing machine's real programme line-up from its brand and
  /// model alone — built once, from the AI's own knowledge of the appliance,
  /// rather than asked again for every garment. The result is stored exactly
  /// like a chosen brand archetype: same type, same [ProgramMatcher].
  Future<WasherProfile> identifyWasher({
    required String brand,
    required String model,
  }) async {
    final json = await _postJson('machine/washer', {
      'brand': brand,
      'model': model,
    });
    return WasherProfile.fromJson(json);
  }

  /// The dryer counterpart of [identifyWasher].
  Future<DryerProfile> identifyDryer({
    required String brand,
    required String model,
  }) async {
    final json = await _postJson('machine/dryer', {
      'brand': brand,
      'model': model,
    });
    return DryerProfile.fromJson(json);
  }

  /// How to get a stain out of one particular garment.
  ///
  /// The garment is described in the words the app already shows on its own
  /// screens rather than as a structure: the model reasons better about
  /// "70% Wool, 30% Polyester" than about an enum map, and it keeps the server
  /// from growing a second, drifting copy of the wardrobe model.
  ///
  /// What comes back is **unvetted**. Nothing here checks it against the
  /// garment's care — that is `StainSafety`'s job in the core, against the real
  /// values rather than the summary sent up. A caller that showed this
  /// directly would be showing a wool jumper a bleach soak.
  Future<StainAdvice> adviseOnStain({
    required String substance,
    required String fabric,
    required String care,
    String? color,
    String? note,
    ScanImage? photo,
  }) async {
    final json = await _postForm(
      'care/stain',
      fields: {
        'substance': substance,
        'fabric': fabric,
        'care': care,
        'color': ?color,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
      photo: photo,
    );
    return StainAdvice.fromJson(json);
  }

  /// The same advice, delivered as each step is written.
  ///
  /// Still **unvetted**, exactly as [adviseOnStain] is, and the streaming makes
  /// that more pressing rather than less: the vetting has to happen per step,
  /// as each one lands, because a caller that waited for the end to check
  /// anything would have given up the entire benefit.
  ///
  /// Ends without a [StainDone] if the connection dropped. The caller is
  /// expected to notice — a truncated treatment reads exactly like a short one,
  /// and the missing tail is usually the step about checking the mark before it
  /// goes near heat.
  Stream<StainStreamEvent> streamStainAdvice({
    required String substance,
    required String fabric,
    required String care,
    String? color,
    String? note,
    ScanImage? photo,
  }) async* {
    final request =
        http.MultipartRequest('POST', baseUrl.resolve('v1/care/stain/stream'))
          ..fields.addAll({
            'substance': substance,
            'fabric': fabric,
            'care': care,
            'color': ?color,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          });

    if (photo != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'photo',
          photo.bytes,
          filename: 'stain.${photo.mimeType.split('/').last}',
          contentType: _mediaType(photo.mimeType),
        ),
      );
    }

    final http.StreamedResponse streamed;
    try {
      streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 90));
    } on Exception catch (error) {
      throw _unreachable(error);
    }

    if (streamed.statusCode != 200) {
      // Still an ordinary failure: nothing has been shown yet, and the server
      // rejects a bad request before it starts streaming.
      throw _failureFor(await http.Response.fromStream(streamed));
    }

    await for (final line
        in streamed.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (!line.startsWith('data:')) continue;

      final payload = line.substring('data:'.length).trim();
      if (payload.isEmpty) continue;

      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, Object?>) continue;

      if (StainStreamEvent.fromJson(decoded)
          case final StainStreamEvent event) {
        if (event is StainDone) lastDiagnostics = event.diagnostics;
        yield event;
      }
    }
  }

  /// What a photograph shows of a garment's condition.
  ///
  /// Every photograph is sent rather than one. Wear is not evenly distributed —
  /// cuffs, underarms, the seat — and a reader given only the front shot
  /// reports a jumper as fine because the pilling is under the arms.
  ///
  /// What comes back is **unvetted**. A wear observation changes the condition
  /// grade and how the garment is washed, so `ConditionReview` in the core
  /// decides which are worth putting to the user, and the user decides the
  /// rest. A caller that recorded these directly would let a shadow in the
  /// weave change somebody's laundry.
  Future<List<ObservedWear>> readCondition({
    required List<ScanImage> images,
    required String garment,
    String? fabric,
    String? known,
  }) async {
    if (images.isEmpty) {
      throw const ScanFailure(
        'No photograph was provided.',
        isRetryable: false,
      );
    }

    final json = await _postForm(
      'care/condition',
      fields: {'garment': garment, 'fabric': ?fabric, 'known': ?known},
      files: [for (final image in images) ('images', image)],
    );
    return observedWearFromJson(json);
  }

  /// Outfits a model thinks would work, from the wardrobe it is given.
  ///
  /// Sends facts rather than photographs: the wardrobe already holds type,
  /// colour, pattern, fit and fabric from when each garment was scanned, and
  /// re-uploading forty pictures to derive them again would cost a multiple of
  /// the time for facts the app is surer about than a fresh glance would be.
  ///
  /// What comes back is **unvetted**, exactly as stain advice is. The ids may
  /// name garments that do not exist and the outfits may be structurally
  /// impossible; `StyleVetting` in the core checks both against the real
  /// wardrobe. A caller that showed these directly would be offering people
  /// clothes they do not own.
  ///
  /// The whole wardrobe is sent rather than a sample. A stylist choosing from
  /// a truncated list would silently never suggest half of somebody's clothes,
  /// and at roughly thirty tokens a garment even a large wardrobe is a small
  /// fraction of what a single photograph costs.
  /// With [suggestGaps] the same call also names pieces the wardrobe does not
  /// have — one request rather than two, since the whole wardrobe is already
  /// in the prompt. The type vocabulary goes up with it so the list the model
  /// may name from and the list `GapVetting` resolves against cannot drift.
  Future<StyleAnswer> proposeOutfits({
    required List<WardrobeItem> wardrobe,
    required String occasion,
    String? season,
    int count = 4,
    String? note,
    bool suggestGaps = false,
    OccasionHistory occasions = const OccasionHistory.empty(),
  }) async {
    if (wardrobe.isEmpty) {
      throw const ScanFailure(
        'There is nothing in your wardrobe to style yet.',
        isRetryable: false,
      );
    }

    final body = await _postJsonBody('style/outfits', {
      'occasion': occasion,
      'season': ?season,
      'count': count,
      'wardrobe': [
        for (final item in wardrobe)
          styleCandidateJson(item, wornFor: occasions.learnedFor(item.id)),
      ],
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      if (suggestGaps) ...{
        'suggestGaps': true,
        'stylableTypes': stylableTypeLabels,
      },
    });

    return (
      outfits: styleProposalsFromJson(styleResultList(body['result'])),
      // Absent on a server built before gaps existed, which reads as "none".
      pieces: pieceProposalsFromJson(body['pieces']),
    );
  }

  /// Answers a question in words.
  ///
  /// The wardrobe rides along so the answer can be about the user's actual
  /// clothes rather than clothes in general — "can I tumble dry the navy
  /// jumper" is the question people have, and it is unanswerable without
  /// knowing what the navy jumper is made of.
  ///
  /// Capped at [wardrobeContextLimit] garments. A large wardrobe would
  /// otherwise put its whole contents into the prompt of every message of
  /// every conversation, which is slow and is billed by the token. The true
  /// size goes up with it so the answer can say it is working from part of the
  /// wardrobe — without that, a garment left out reads as a garment not owned.
  ///
  /// [history] is the conversation so far, oldest first, without the question
  /// being asked now. The server holds none of it: it is a record of what
  /// somebody asked about their clothes, and this service keeps nothing.
  ///
  /// Trimmed to the most recent [historyLimit] turns, for the reason the
  /// wardrobe is capped — and with a sharper failure behind it. The server
  /// refuses a longer history with a 422, which this client classes as *not*
  /// retryable, so an uncapped conversation does not degrade: past the limit
  /// every further question fails permanently, and the only way out is a
  /// Clear button nobody would connect to the cause.
  Future<String> askQuestion({
    required String question,
    required List<WardrobeItem> wardrobe,
    List<({bool fromUser, String text})> history = const [],
  }) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      throw const ScanFailure('Ask a question first.', isRetryable: false);
    }

    final sent = wardrobe.take(wardrobeContextLimit).toList();

    // The *most recent* turns, not the first: a long conversation's opening
    // exchange matters less than what was said a moment ago, and "and the
    // black one?" is unanswerable without the turn above it.
    final recent = history.length <= historyLimit
        ? history
        : history.sublist(history.length - historyLimit);

    final body = await _postJsonBody('chat/ask', {
      'question': trimmed,
      if (recent.isNotEmpty)
        'history': [
          for (final turn in recent)
            {'role': turn.fromUser ? 'user' : 'assistant', 'text': turn.text},
        ],
      'wardrobe': [for (final item in sent) chatGarmentJson(item)],
      if (wardrobe.length > sent.length) 'wardrobeTotal': wardrobe.length,
    });

    final reply = body['reply'];
    if (reply is! String || reply.trim().isEmpty) {
      throw const ScanFailure('The answer came back empty. Try asking again.');
    }
    return reply.trim();
  }

  /// How many garments a question may carry with it.
  ///
  /// Matches the server's own cap. Kept the same number on both sides so a
  /// wardrobe just over the line is trimmed here rather than rejected there —
  /// a 422 in the middle of a conversation is a far worse answer than one
  /// working from ninety-nine garments instead of a hundred and one.
  static const wardrobeContextLimit = 120;

  /// How many earlier turns a question may carry with it.
  ///
  /// Matches the server's own cap, for the same reason the wardrobe limit
  /// does: trimming here costs a little context, and hitting the limit there
  /// costs the conversation.
  static const historyLimit = 40;

  /// A draft listing, read from photographs of a garment for sale.
  ///
  /// At most [describePhotoLimit] photographs go up, and they are the first ones
  /// given. Which are worth the server's reading is the caller's decision — the
  /// cover and the brand tag before a third view of a sleeve — and this takes
  /// no view on it, only enforces the cap so that a caller with more is trimmed
  /// here and not rejected there.
  ///
  /// What comes back is a **proposal**, as everything the server reads is. It
  /// is not a listing and decides nothing about one: `Listing.fromFacts` in
  /// the core makes the draft, and the person edits the rest.
  ///
  /// The server also accepts a `context` of what is already known about the
  /// garment. Versions that started listings from the wardrobe sent one; this
  /// one never does, because a listing knows only its photographs.
  ///
  /// A response with no title cannot be a draft at all, and is a
  /// [ScanContractError] like any other the app cannot read. Everything else
  /// the photographs did not show is simply absent.
  Future<ListingFacts> describeListing(List<ScanImage> images) async {
    if (images.isEmpty) {
      throw const ScanFailure(
        'No photograph was provided.',
        isRetryable: false,
      );
    }

    final json = await _postForm(
      'sell/describe',
      fields: const {},
      files: [
        for (final image in images.take(describePhotoLimit)) ('images', image),
      ],
    );

    try {
      return listingFactsFromJson(json);
    } on FormatException catch (error) {
      throw ScanContractError(error.message);
    }
  }

  /// How many photographs a listing's description may carry with it.
  ///
  /// Matches the server's own cap, for the reason [wardrobeContextLimit] does:
  /// trimming here costs the reading a view of the garment, and hitting the
  /// limit there costs the whole call.
  static const describePhotoLimit = 4;

  /// Comparable listings and retail prices for something being sold.
  ///
  /// [request] is the body `priceSearchRequestJson` in the core writes, passed
  /// through as it is: the phrases to search for, and enough about the garment
  /// for the server to judge which results are alike.
  ///
  /// **A search that found nothing is an answer, not a failure.** When the
  /// server has no search key, has used up its free allowance, or its search
  /// service is down, it still answers 200 with a status and empty lists, and
  /// this returns that [PriceSearch] like any other. A listing can be written
  /// and priced by hand without a search, and the links beside the price are
  /// there for exactly this; a screen that met these as exceptions would put an
  /// error over a feature with a working fallback. Only a call that could not
  /// be made or answered at all — no connection, a 503 from the host — throws.
  ///
  /// The prices are vetted twice: by the server, against the pages they came
  /// from, and again by `priceSearchFromJson`, which skips anything that is not
  /// a link to open, a price to use, or in US dollars.
  Future<PriceSearch> searchPrices(Map<String, Object?> request) async =>
      priceSearchFromJson(await _postJson('sell/prices', request));

  /// The garment with its background removed.
  ///
  /// Returns null when the server could not separate it — a plain refusal
  /// rather than an exception, because a missing cutout is a cosmetic loss and
  /// must never stop an item being saved. The wardrobe falls back to the
  /// colour swatch and the user is none the wiser.
  Future<Uint8List?> cutout(ScanImage image) async =>
      (await cutoutAttempt(image)).bytes;

  /// [cutout], and also how long the server asked to be left alone for.
  ///
  /// A bulk caller needs the difference between "this garment cannot be cut
  /// out" and "you are going too fast": the first is final, the second is worth
  /// waiting out. `retryAfter` is set only from a 429.
  ///
  /// Made on the phone first ([onDevice]), which costs no request and so no
  /// rate limit; the server is asked only when that cannot be done.
  Future<({Uint8List? bytes, Duration? retryAfter})> cutoutAttempt(
    ScanImage image,
  ) async {
    final local = await onDevice.cut(Uint8List.fromList(image.bytes));
    if (local != null) return (bytes: local, retryAfter: null);

    final request = http.MultipartRequest(
      'POST',
      baseUrl.resolve('v1/image/cutout'),
    );
    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        image.bytes,
        filename: 'garment.${image.mimeType.split('/').last}',
        contentType: _mediaType(image.mimeType),
      ),
    );

    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 45));
      if (streamed.statusCode != 200) {
        await streamed.stream.drain<void>();
        return (
          bytes: null,
          retryAfter: streamed.statusCode == 429
              ? _retryAfterOf(streamed.headers['retry-after']) ??
                    const Duration(seconds: 5)
              : null,
        );
      }
      return (
        bytes: Uint8List.fromList(await streamed.stream.toBytes()),
        retryAfter: null,
      );
    } on Exception {
      return (bytes: null, retryAfter: null);
    }
  }

  /// Whether the server is reachable and configured.
  ///
  /// `/health` reports `degraded` at 200 rather than failing, so a
  /// misconfigured provider can be told apart from an unreachable host — which
  /// is the difference between "check your settings" and "check your wifi".
  ///
  /// The timeout is generous because a free-tier host sleeps when idle and
  /// takes the better part of a minute to wake. Five seconds — long enough for
  /// any server that is actually running — reported a correctly configured
  /// backend as unreachable, which is the one answer this call exists to rule
  /// out. Waiting is the honest behaviour; [wakingAfter] is how the screen
  /// explains the wait.
  Future<({bool reachable, String status, String? problem})> health() async {
    try {
      final response = await _client
          .get(baseUrl.resolve('v1/health'))
          .timeout(const Duration(seconds: 60));
      final json = jsonDecode(response.body) as Map<String, Object?>;
      return (
        reachable: true,
        status: json['status'] as String? ?? 'unknown',
        problem: json['problem'] as String?,
      );
    } on Exception catch (error) {
      return (reachable: false, status: 'unreachable', problem: '$error');
    }
  }

  void close() => _client.close();

  Future<Map<String, Object?>> _post(
    String path, {
    required List<(String, ScanImage)> files,
  }) async {
    final request = http.MultipartRequest('POST', baseUrl.resolve('v1/$path'));
    for (final (field, image) in files) {
      request.files.add(
        http.MultipartFile.fromBytes(
          field,
          image.bytes,
          filename: 'upload.${image.mimeType.split('/').last}',
          contentType: _mediaType(image.mimeType),
        ),
      );
    }

    final http.Response response;
    try {
      // A cold start on a sleeping host can take most of a minute on its own,
      // before the model has been called at all. Sixty seconds covered the
      // model but not the wait in front of it, so a scan could time out having
      // never actually failed.
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 90));
      response = await http.Response.fromStream(streamed);
    } on Exception catch (error) {
      throw _unreachable(error);
    }

    return _decodeResult(response);
  }

  /// A form post with an optional file, for a call that is mostly text.
  ///
  /// Neither [_post] nor [_postJson] fits: the stain endpoint takes several
  /// text fields *and* a photograph that is usually absent, and sending the
  /// text as JSON would mean two request shapes for one endpoint depending on
  /// whether a picture was attached.
  Future<Map<String, Object?>> _postForm(
    String path, {
    required Map<String, String> fields,
    ScanImage? photo,
    List<(String, ScanImage)> files = const [],
  }) async {
    final request = http.MultipartRequest('POST', baseUrl.resolve('v1/$path'))
      ..fields.addAll(fields);

    if (photo != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'photo',
          photo.bytes,
          filename: 'stain.${photo.mimeType.split('/').last}',
          contentType: _mediaType(photo.mimeType),
        ),
      );
    }

    for (final (field, image) in files) {
      request.files.add(
        http.MultipartFile.fromBytes(
          field,
          image.bytes,
          filename: 'upload.${image.mimeType.split('/').last}',
          contentType: _mediaType(image.mimeType),
        ),
      );
    }

    final http.Response response;
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 90));
      response = await http.Response.fromStream(streamed);
    } on Exception catch (error) {
      throw _unreachable(error);
    }

    return _decodeResult(response);
  }

  /// The same request as [_post], for a call with no file to upload — brand
  /// and model text, not an image.
  Future<Map<String, Object?>> _postJson(
    String path,
    Map<String, Object?> body,
  ) async => _resultOf(await _postJsonBody(path, body));

  /// A JSON post whose answer is unwrapped by the caller.
  ///
  /// Every endpoint but one returns a `result` object, so [_postJson] is what
  /// callers want. The stylist returns a `result` *array*, which [_resultOf]
  /// would reject — so the two calls share everything up to the unwrapping and
  /// differ only there.
  Future<Map<String, Object?>> _postJsonBody(
    String path,
    Map<String, Object?> body,
  ) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            baseUrl.resolve('v1/$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 90));
    } on Exception catch (error) {
      throw _unreachable(error);
    }

    return _decodeBody(response);
  }

  /// The tail every call shares once a response has actually arrived: fail on
  /// a bad status and record diagnostics.
  Map<String, Object?> _decodeBody(http.Response response) {
    if (response.statusCode != 200) {
      throw _failureFor(response);
    }

    final body = jsonDecode(response.body) as Map<String, Object?>;
    lastDiagnostics = body['diagnostics'] == null
        ? null
        : ScanDiagnostics.fromJson(
            body['diagnostics']! as Map<String, Object?>,
          );
    return body;
  }

  /// [_decodeBody], plus the `result` object almost every endpoint returns.
  Map<String, Object?> _decodeResult(http.Response response) =>
      _resultOf(_decodeBody(response));

  Map<String, Object?> _resultOf(Map<String, Object?> body) {
    final result = body['result'];
    if (result is! Map<String, Object?>) {
      throw ScanContractError('the response had no "result"');
    }
    return result;
  }

  /// Turns an error response into something worth showing a user.
  ///
  /// The server's `detail` is written for people, so it is preferred when
  /// present. The status code decides whether retrying makes sense: a 422 means
  /// this photograph will never work, and telling someone to try again would
  /// waste their time.
  ScanFailure _failureFor(http.Response response) {
    String? detail;
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['detail'] is String) {
        detail = body['detail'] as String;
      }
    } on FormatException {
      // A non-JSON error body is a proxy or a crash. Nothing to salvage, and
      // it is deliberately not echoed — an error page can contain anything.
      detail = null;
    }

    return switch (response.statusCode) {
      413 => ScanFailure(
        detail ?? 'That photo is too large.',
        isRetryable: false,
      ),
      422 => ScanFailure(
        detail ?? 'That photo could not be read.',
        isRetryable: false,
      ),
      // The free tier's ordinary failure, and a temporary one: the same
      // request works a minute later. Said so, with the wait when the server
      // gave one, because "The scan failed (429)" reads as broken and sends
      // someone straight back into the same limit.
      429 => ScanFailure(
        _busy(detail, _retryAfterOf(response.headers['retry-after'])),
        retryAfter: _retryAfterOf(response.headers['retry-after']),
      ),
      503 => ScanFailure(detail ?? 'Scanning is unavailable right now.'),
      _ => ScanFailure(detail ?? 'The scan failed (${response.statusCode}).'),
    };
  }

  static String _busy(String? detail, Duration? wait) {
    final what = detail ?? 'The AI service is busy right now.';
    return switch (wait) {
      null => '$what Wait a minute and try again.',
      final wait when wait.inSeconds < 1 => '$what Try again.',
      final wait => '$what Try again in about ${wait.inSeconds} seconds.',
    };
  }

  /// A `Retry-After` header as a duration: seconds, or an HTTP date.
  static Duration? _retryAfterOf(String? header) {
    if (header == null) return null;
    final seconds = int.tryParse(header.trim());
    if (seconds != null) return Duration(seconds: seconds < 0 ? 0 : seconds);
    final at = _httpDate(header.trim());
    if (at == null) return null;
    final wait = at.difference(DateTime.now());
    return wait.isNegative ? Duration.zero : wait;
  }

  /// An IMF-fixdate — `Sun, 06 Nov 1994 08:49:37 GMT` — or null.
  ///
  /// By hand rather than `dart:io`'s `HttpDate`, which the web build has no
  /// access to. Only the one format the standard requires servers to send.
  static DateTime? _httpDate(String text) {
    final match = _fixdate.firstMatch(text);
    if (match == null) return null;
    final month = _months.indexOf(match.group(2)!.toLowerCase());
    if (month < 0) return null;
    return DateTime.utc(
      int.parse(match.group(3)!),
      month + 1,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
  }

  static final _fixdate = RegExp(
    r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  );
  static const _months = [
    'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
  ];
}

/// The content type to send a part as.
///
/// Returns null for anything malformed rather than throwing: the server sniffs
/// the magic bytes anyway and will reject a file that is not really an image,
/// so a missing header produces a clear 422 instead of a client-side crash.
MediaType? _mediaType(String mimeType) {
  final parts = mimeType.split('/');
  return parts.length == 2 ? MediaType(parts[0], parts[1]) : null;
}
