/// How the app moves.
///
/// Motion here answers a touch or says where something went; none of it is
/// decoration that has to be waited for. So it is short, it never blocks a
/// tap, and all of it is gone when the phone asks for reduced motion.
///
///  * [Pressable] — a tile or card gives a little under the finger and answers
///    a pointer hovering over it.
///  * [Arrive] — content that has just been swapped fades and slides in.
///  * [Reveal] — newly shown content (a streamed step, a first-time card) eases
///    in once without re-running on rebuilds.
///  * [ContentSwitch] — loading-to-content and state swaps fade cleanly.
///  * [SmoothExpand] — inline detail panels open and close smoothly.
///  * [GarmentHero] — a garment's picture travels from the wardrobe to its page.
///  * [BrowserBack] and [CalmCupertinoTransitions] — no second slide after the
///    browser has already played its own.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderImage;
import 'package:wardrobe_core/wardrobe_core.dart';

/// [duration], or nothing under reduced motion.
Duration motion(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

/// A state change under the finger: a ring, a dot, a press.
const quick = Duration(milliseconds: 140);

/// A change of content.
const arrival = Duration(milliseconds: 240);

/// Shrinks its child slightly while a finger is down on it, and gives a gentle
/// lift when a mouse or trackpad hovers over it.
///
/// Watches the pointer without claiming it, so whatever the child does with a
/// tap, a long-press or a scroll is unchanged. Lets go as soon as the finger
/// travels, because by then it is a scroll and not a press.
class Pressable extends StatefulWidget {
  const Pressable({required this.child, this.enabled = true, super.key});

  final Widget child;

  /// False for a card that does nothing when tapped: giving under the finger
  /// is a promise that something will happen.
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  static const _slop = 10.0;

  Offset? _downAt;
  bool _hovered = false;

  void _release([Object? _]) {
    // Still told about a finger after its card has gone: a long-press that
    // turns the wardrobe into a selection rebuilds it mid-press.
    if (mounted && _downAt != null) setState(() => _downAt = null);
  }

  void _setHovered(bool value) {
    if (mounted && _hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final still = MediaQuery.disableAnimationsOf(context);
    final scale = still
        ? 1.0
        : _downAt != null
        ? 0.965
        : _hovered
        ? 1.01
        : 1.0;

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Listener(
        onPointerDown: (event) => setState(() => _downAt = event.position),
        onPointerMove: (event) {
          final from = _downAt;
          if (from != null && (event.position - from).distance > _slop) {
            _release();
          }
        },
        onPointerUp: _release,
        onPointerCancel: _release,
        child: AnimatedScale(
          scale: scale,
          duration: motion(context, quick),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Fades and nudges [child] into place once when it first enters the tree.
///
/// For newly appearing rows or streamed steps — never use this on every tile
/// in a long scrolling list, where offscreen items rebuild as they enter view.
/// Instant under reduced motion, and does not replay on parent rebuilds.
class Reveal extends StatefulWidget {
  const Reveal({
    required this.child,
    this.from = const Offset(0, 0.04),
    this.duration = arrival,
    super.key,
  });

  final Offset from;
  final Duration duration;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _eased = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _eased.drive(Tween(begin: 0.25, end: 1)),
    child: SlideTransition(
      position: _eased.drive(Tween(begin: widget.from, end: Offset.zero)),
      child: widget.child,
    ),
  );
}

/// Cross-fades cleanly between loading, empty, error and loaded states.
///
/// Pass a distinct [Key] on each logical state (e.g. `ValueKey('loading')` vs
/// `ValueKey('data')`). Input is never delayed, and under reduced motion the
/// swap is immediate.
class ContentSwitch extends StatelessWidget {
  const ContentSwitch({
    required this.child,
    this.duration = arrival,
    this.alignment = Alignment.topCenter,
    super.key,
  });

  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final active = motion(context, duration);
    return AnimatedSwitcher(
      duration: active,
      reverseDuration: motion(context, quick),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: alignment,
        children: [...previousChildren, ?currentChild],
      ),
      child: child,
    );
  }
}

/// Opens and closes an inline detail panel smoothly, or jumps under reduced
/// motion.
class SmoothExpand extends StatelessWidget {
  const SmoothExpand({required this.expanded, required this.child, super.key});

  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Skip AnimatedSize under reduced motion: passing Duration.zero triggers a
    // Flutter assertion when the child shrinks inside performLayout.
    if (MediaQuery.disableAnimationsOf(context)) {
      return expanded ? child : const SizedBox.shrink();
    }
    return ClipRect(
      child: AnimatedSize(
        duration: arrival,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: expanded
            ? TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: arrival,
                curve: Curves.easeOutCubic,
                builder: (_, value, child) =>
                    Opacity(opacity: value, child: child),
                child: child,
              )
            : const SizedBox(width: double.infinity),
      ),
    );
  }
}

/// Fades [child] in, with a small slide, each time [trigger] changes.
///
/// The child is the same widget throughout, never an old copy beside a new one,
/// so its scroll position and state are untouched. Nothing plays the first
/// time: a screen that is opening already has a transition of its own.
class Arrive extends StatefulWidget {
  const Arrive({
    required this.trigger,
    required this.child,
    this.from = const Offset(0, 0.015),
    super.key,
  });

  final Object? trigger;

  /// Where it slides from, as a fraction of its size.
  final Offset from;
  final Widget child;

  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: arrival,
    value: 1,
  );
  late final Animation<double> _eased = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void didUpdateWidget(Arrive old) {
    super.didUpdateWidget(old);
    if (old.trigger == widget.trigger) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    // Not from nothing: a place opened for the first time takes a moment to
    // build, and that moment would be spent on an empty screen.
    opacity: _eased.drive(Tween(begin: 0.3, end: 1)),
    child: SlideTransition(
      position: _eased.drive(Tween(begin: widget.from, end: Offset.zero)),
      child: widget.child,
    ),
  );
}

/// Whether the screen is changing because the *browser* went back.
///
/// Swiping from the edge in Safari, or in the app saved to an iPhone's home
/// screen, is the browser's own gesture: it slides its picture of the page
/// away under the finger, and only then tells the app. Playing the app's
/// transition as well shows the same page leaving twice.
///
/// True from the moment the browser reports it until any transition it started
/// would have finished. Registered by the app before the router, so it has
/// heard by the time the router acts.
class BrowserBack extends ValueNotifier<bool> with WidgetsBindingObserver {
  BrowserBack._() : super(false);

  static final BrowserBack instance = BrowserBack._();

  static const _settles = Duration(milliseconds: 700);
  Timer? _timer;

  void attach() => WidgetsBinding.instance.addObserver(this);

  void detach() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    value = false;
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    value = true;
    _timer?.cancel();
    _timer = Timer(_settles, () => value = false);
    // Heard, not handled: the router still has to act on it.
    return Future.value(false);
  }
}

/// The iPhone's page slide, except on a page the browser has already slid away.
///
/// Only the leaving direction is dropped, so opening a page, the app's own Back
/// arrow and the drag from the edge in an installed native build all move as
/// they always did.
class CalmCupertinoTransitions extends CupertinoPageTransitionsBuilder {
  const CalmCupertinoTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final slidAlready = BrowserBack.instance.value;
    Animation<double> calm(Animation<double> of) =>
        slidAlready && of.status == AnimationStatus.reverse
        ? kAlwaysDismissedAnimation
        : of;
    return super.buildTransitions(
      route,
      context,
      calm(animation),
      calm(secondaryAnimation),
      child,
    );
  }
}

/// A garment's picture, which travels between the wardrobe and its page.
///
/// Off in a place that is not on screen: the bottom bar keeps every place
/// alive, and opening a garment from Laundry would otherwise fly its picture in
/// from a wardrobe nobody is looking at. Off after a browser back too, where
/// the page has already gone.
class GarmentHero extends StatelessWidget {
  const GarmentHero({
    required this.id,
    required this.child,
    this.tile,
    super.key,
  });

  final ItemId id;

  /// Left in the picture's place while it is away, so a tile in the grid stays
  /// a tile. Null leaves the place empty.
  final Color? tile;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: BrowserBack.instance,
    builder: (context, browserBack, child) => HeroMode(
      enabled:
          !browserBack &&
          TickerMode.valuesOf(context).enabled &&
          !MediaQuery.disableAnimationsOf(context),
      child: child!,
    ),
    child: Hero(
      tag: 'garment-${id.value}',
      transitionOnUserGestures: true,
      placeholderBuilder: (_, size, child) =>
          _Away(id: id, size: size, tile: tile, child: child),
      flightShuttleBuilder: (_, _, _, from, to) {
        final picture = _PictureInFlight.of(from);
        return _Flying(id: id, child: picture ?? (to.widget as Hero).child);
      },
      child: child,
    ),
  );
}

/// The picture already on screen, carried across as it is.
///
/// Building the thumbnail afresh for the flight would decode the photograph
/// again at every size on the way, and show the drawn stand-in for the garment
/// until that was done: the clothes would change shape in mid-air.
class _PictureInFlight extends StatefulWidget {
  const _PictureInFlight({
    required this.image,
    required this.fit,
    required this.place,
  });

  final ui.Image image;
  final BoxFit? fit;

  /// Where the picture sits in its tile, as fractions of the tile.
  final Rect place;

  /// Null when the garment has no photograph on screen, only its drawing.
  static Widget? of(BuildContext hero) {
    RenderImage? found;
    void look(RenderObject object) {
      if (found != null) return;
      if (object is RenderImage && object.image != null) {
        found = object;
      } else {
        object.visitChildren(look);
      }
    }

    final tile = hero.findRenderObject();
    if (tile is! RenderBox || !tile.hasSize || tile.size.isEmpty) return null;
    look(tile);
    final picture = found;
    if (picture == null) return null;
    final at = MatrixUtils.transformRect(
      picture.getTransformTo(tile),
      Offset.zero & picture.size,
    );
    return _PictureInFlight(
      image: picture.image!.clone(),
      fit: picture.fit,
      place: Rect.fromLTWH(
        at.left / tile.size.width,
        at.top / tile.size.height,
        at.width / tile.size.width,
        at.height / tile.size.height,
      ),
    );
  }

  @override
  State<_PictureInFlight> createState() => _PictureInFlightState();
}

class _PictureInFlightState extends State<_PictureInFlight> {
  @override
  void didUpdateWidget(_PictureInFlight old) {
    super.didUpdateWidget(old);
    if (!identical(old.image, widget.image)) old.image.dispose();
  }

  @override
  void dispose() {
    widget.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Stack(
      children: [
        Positioned(
          left: widget.place.left * box.maxWidth,
          top: widget.place.top * box.maxHeight,
          width: widget.place.width * box.maxWidth,
          height: widget.place.height * box.maxHeight,
          child: RawImage(
            image: widget.image,
            fit: widget.fit,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ],
    ),
  );
}

/// The garments whose pictures are in the air right now.
final _inTheAir = ValueNotifier<Set<ItemId>>(const {});

/// Marks a garment as in the air for exactly as long as its flight is drawn.
class _Flying extends StatefulWidget {
  const _Flying({required this.id, required this.child});

  final ItemId id;
  final Widget child;

  @override
  State<_Flying> createState() => _FlyingState();
}

class _FlyingState extends State<_Flying> {
  // After the frame, both times: these run while widgets are being built, when
  // nothing may ask for another to be rebuilt. One frame late shows nothing
  // amiss, since a flight starts and ends exactly over the place it left.
  void _afterFrame(Set<ItemId> Function() next) => WidgetsBinding.instance
    ..addPostFrameCallback((_) => _inTheAir.value = next())
    ..ensureVisualUpdate();

  @override
  void initState() {
    super.initState();
    _afterFrame(() => {..._inTheAir.value, widget.id});
  }

  @override
  void dispose() {
    final id = widget.id;
    _afterFrame(() => {..._inTheAir.value}..remove(id));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What stands in the picture's place, only while it is in the air.
///
/// A [Hero] keeps its stand-in after the page has opened, until a flight brings
/// the picture home. Not every way back has one (a browser back does not), and
/// a stand-in that trusted the flight to come left an empty tile in the
/// wardrobe until the app was reopened. So with nothing in the air this is the
/// picture itself.
class _Away extends StatelessWidget {
  const _Away({
    required this.id,
    required this.size,
    required this.tile,
    required this.child,
  });

  final ItemId id;
  final Size size;
  final Color? tile;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _inTheAir,
    child: child,
    builder: (_, flying, child) => flying.contains(id)
        ? SizedBox.fromSize(
            size: size,
            child: tile == null ? null : ColoredBox(color: tile!),
          )
        : child!,
  );
}
