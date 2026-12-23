/// One finger on a picture that can also be zoomed.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Turns the page with a sideways drag, and reports an up or down one.
///
/// Goes *inside* the zoomable picture, where it hears a movement first. From
/// outside, a quick flick lost: its first movement is already long enough for
/// an [InteractiveViewer] to claim it as a pan, even with panning off, and
/// nothing happened at all.
///
/// Switch it off with [enabled] while the picture is magnified, when a drag
/// pans it instead.
class OneFingerDrags extends StatefulWidget {
  const OneFingerDrags({
    required this.enabled,
    required this.child,
    this.pages,
    this.onPullStart,
    this.onPull,
    this.onPullEnd,
    this.onPullCancel,
    super.key,
  });

  final bool enabled;

  /// The pager the picture is in, or null when there is nothing to turn to.
  final PageController? pages;

  final VoidCallback? onPullStart;

  /// Called with how far the finger has moved down since last time.
  final ValueChanged<double>? onPull;

  /// Called with the speed the finger let go at, in pixels a second.
  final ValueChanged<double>? onPullEnd;
  final VoidCallback? onPullCancel;
  final Widget child;

  @override
  State<OneFingerDrags> createState() => _OneFingerDragsState();
}

class _OneFingerDragsState extends State<OneFingerDrags>
    with AutomaticKeepAliveClientMixin {
  Drag? _swipe;

  /// Kept by the pager while a finger is moving it. A page dragged all the way
  /// off the screen would otherwise be thrown out with the finger still on it,
  /// and the pager left stuck wherever that happened.
  @override
  bool get wantKeepAlive => _swipe != null;

  void _startSwipe(DragStartDetails details) {
    _swipe = widget.pages!.position.drag(details, () {
      _swipe = null;
      if (mounted) updateKeepAlive();
    });
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RawGestureDetector(
      // The pager already tells a screen reader that it scrolls.
      excludeFromSemantics: true,
      gestures: {
        if (widget.enabled && widget.pages != null)
          _OneFingerSwipe:
              GestureRecognizerFactoryWithHandlers<_OneFingerSwipe>(
                _OneFingerSwipe.new,
                (swipe) => swipe
                  ..onStart = _startSwipe
                  ..onUpdate = ((details) => _swipe?.update(details))
                  ..onEnd = ((details) => _swipe?.end(details))
                  ..onCancel = (() => _swipe?.cancel()),
              ),
        if (widget.enabled && widget.onPull != null)
          _OneFingerPull: GestureRecognizerFactoryWithHandlers<_OneFingerPull>(
            _OneFingerPull.new,
            (pull) => pull
              ..onStart = ((_) => widget.onPullStart?.call())
              ..onUpdate = ((details) => widget.onPull!(details.delta.dy))
              ..onEnd = ((details) =>
                  widget.onPullEnd?.call(details.primaryVelocity ?? 0))
              ..onCancel = (() => widget.onPullCancel?.call()),
          ),
      },
      child: widget.child,
    );
  }
}

/// Stands aside for a pinch: a second finger means the picture is being
/// zoomed, not moved.
mixin _OneFinger on OneSequenceGestureRecognizer {
  int? _finger;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_finger != null && _finger != event.pointer) {
      resolve(GestureDisposition.rejected);
      return;
    }
    _finger = event.pointer;
    super.addAllowedPointer(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _finger = null;
    super.didStopTrackingLastPointer(pointer);
  }
}

class _OneFingerSwipe = HorizontalDragGestureRecognizer with _OneFinger;
class _OneFingerPull = VerticalDragGestureRecognizer with _OneFinger;
