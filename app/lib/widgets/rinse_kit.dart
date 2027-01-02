/// The small shared pieces of the Rinse look, so screens compose them instead
/// of re-deriving radii, edges and tints.
///
/// Everything here reads `RinseShape`, `LaundryStageColors` and the
/// `ColorScheme`; none of it has a colour of its own.
///
///  * [RinseCard] — a card with padding and an optional tap.
///  * [GroupCard] — a card of rows under an optional label, hairlines between.
///  * [SectionLabel] — the small heading above a group or a list.
///  * [GarmentWell] — the soft tinted square a garment sits on.
///  * [CountBadge] — the little "×3" pill on a tile.
///  * [StagePill] — one of the Basket / Washing / Drying selectors.
///  * [InsetPanel] — a quiet well inside a card, for a summary or a warning.
///  * [AppBarTitle] — an app bar title that shrinks to fit rather than ellipsise.
///  * [FitLabel] — a button label that shrinks to one line instead of wrapping.
///  * [IconBadge] — an icon on a soft round tint, for empty and status views.
///  * [RinseNavBar] — the bottom bar with its top hairline.
///  * [FadedEdges] — fades the edge of a horizontal scroller that has more.
///  * [ReadableList] — a scrolling screen whose cards stop widening on a desktop.
///  * [ReadableBody] — the same cap for a block inside a list.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'motion.dart';

/// A card: [RinseShape.cardRadius] corners, a soft shadow in Light, a fill in
/// Dark and a hairline in AMOLED — all of it from the theme's `Card`.
///
/// With [onTap] the whole card is a button and ripples inside its corners.
class RinseCard extends StatelessWidget {
  const RinseCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Overrides the card fill, for a selected or highlighted card.
  final Color? color;

  @override
  Widget build(BuildContext context) => Pressable(
    enabled: onTap != null,
    child: Card(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// The heading of a named group of settings — 16 / 800 — shared by the
/// Settings groups and the notes that sit among them, so every group on that
/// screen is titled the same way.
TextStyle? groupHeadingStyle(BuildContext context) => Theme.of(
  context,
).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800);

/// The small heading above a group of rows or a list: 13 / 800, muted.
class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.text, {
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 6),
    super.key,
  });

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// A card of rows, with a [RinseShape.lineSoft] hairline between them and an
/// optional [title] inside the top. For Settings groups and the like.
class GroupCard extends StatelessWidget {
  const GroupCard({required this.children, this.title, super.key});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final soft = context.rinse.lineSoft;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final String title)
            SectionLabel(
              title,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            ),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0 || title != null) Divider(height: 1, color: soft),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// The soft square a garment sits on: [RinseShape.well] at
/// [RinseShape.tileRadius]. With [selected] an accent ring is drawn inside the
/// edge, so a picked garment is plain at a glance without a badge.
class GarmentWell extends StatelessWidget {
  const GarmentWell({
    required this.child,
    this.size,
    this.selected = false,
    this.color,
    super.key,
  });

  final Widget child;

  /// A fixed square, or null to fill what the parent gives.
  final double? size;
  final bool selected;

  /// Replaces the well colour (a thumbnail's backdrop is one).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final rinse = context.rinse;
    final radius = rinse.tileBorderRadius;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedContainer(
        duration: motion(context, quick),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: selected
              ? Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2.5,
                )
              : null,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color ?? rinse.well,
            borderRadius: radius,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// A small pill laid on a tile, "×3": the page's ink with the ground's colour
/// on it.
class CountBadge extends StatelessWidget {
  const CountBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.onSurface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.surface,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

/// One of the three stage selectors (Basket, Washing, Drying): a pill with a
/// coloured dot when idle, filled with the stage colour when [selected].
///
/// [color] and [onColor] come from [LaundryStageColors].
class StagePill extends StatelessWidget {
  const StagePill({
    required this.label,
    required this.color,
    required this.onColor,
    required this.selected,
    this.count,
    this.onTap,
    this.compact = false,
    this.intrinsic = false,
    this.openness,
    super.key,
  });

  final String label;

  /// Sized to its own label, never shrunk or ellipsised, for a row that
  /// scrolls rather than shares a fixed width (large text).
  final bool intrinsic;

  /// Tighter padding, and a label that scales down rather than ellipsising,
  /// for three pills sharing a narrow phone's width.
  final bool compact;

  /// The number in the stage, shown after the label, or null for none.
  final int? count;
  final Color color;
  final Color onColor;
  final bool selected;

  /// How far open the stage is, 0 to 1, while a swipe is between two of them,
  /// so the colour moves with the finger. Null follows [selected].
  final double? openness;
  final VoidCallback? onTap;

  Widget _maybeFlexible({required Widget child}) =>
      intrinsic ? child : Flexible(child: child);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final open = openness ?? (selected ? 1.0 : 0.0);
    // The ink turns over in the middle rather than blending: halfway between
    // dark and light is a grey that reads on neither pill.
    final fg = open >= 0.5 ? onColor : scheme.onSurface;
    final style = Theme.of(
      context,
    ).textTheme.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w800);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Color.lerp(scheme.surfaceContainerHighest, color, open),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : 10,
                vertical: 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: open >= 0.5 ? onColor : color,
                    ),
                  ),
                  SizedBox(width: compact ? 4 : 6),
                  _maybeFlexible(
                    child: compact
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              count == null ? label : '$label $count',
                              maxLines: 1,
                              style: style,
                            ),
                          )
                        : Text(
                            count == null ? label : '$label $count',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A bottom bar wearing the design's top hairline. `NavigationBar` has no
/// border of its own, so the line is drawn here.
class RinseNavBar extends StatelessWidget {
  const RinseNavBar({required this.bar, super.key});

  /// The `NavigationBar` to put the line on.
  final Widget bar;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: bar,
  );
}

/// An icon on a soft round tint: the accent by default, the error colours when
/// [error]. Heads the empty, intro, success and failure views.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {this.size = 88, this.error = false, super.key});

  final IconData icon;

  /// The diameter of the tint; the icon is 45% of it.
  final double size;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: error ? scheme.errorContainer : scheme.primaryContainer,
      ),
      child: Icon(
        icon,
        size: size * 0.45,
        color: error ? scheme.onErrorContainer : scheme.onPrimaryContainer,
      ),
    );
  }
}

/// A quiet panel inside a card: for a summary, a form or a warning that is a
/// step apart from the rows around it.
///
/// A soft well in Light and Dark; in AMOLED the same well with the hairline
/// edge, because a fill that close to black does not hold a shape alone.
class InsetPanel extends StatelessWidget {
  const InsetPanel({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.tint,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Replaces the well fill, for a problem.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final rinse = context.rinse;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: tint ?? rinse.well,
        borderRadius: rinse.tileBorderRadius,
        border: rinse.cardEdge == BorderSide.none
            ? null
            : Border.fromBorderSide(rinse.cardEdge),
      ),
      child: child,
    );
  }
}

/// An app bar title that scales down to fit a narrow phone instead of ending
/// in an ellipsis. Short titles are untouched; only a long one ("Add several
/// garments" at 320 px) is shrunk, and only as far as it must be.
class AppBarTitle extends StatelessWidget {
  const AppBarTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text, maxLines: 1),
  );
}

/// A button label that scales down to stay on one line. For a button that
/// shares a row with another on a 320 px phone, where wrapping a two-word
/// label onto two lines makes the button taller than its neighbour.
class FitLabel extends StatelessWidget {
  const FitLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false),
  );
}

/// Fades the edge of a horizontally scrolling row that has more beyond it, so
/// it is plain that it scrolls. Nothing is faded on a side that is at its end.
///
/// Works both with an explicit [controller] and on a bare horizontal
/// `SingleChildScrollView` / `ListView` via [ScrollNotification].
class FadedEdges extends StatefulWidget {
  const FadedEdges({required this.child, this.controller, super.key});

  final ScrollController? controller;
  final Widget child;

  @override
  State<FadedEdges> createState() => _FadedEdgesState();
}

class _FadedEdgesState extends State<FadedEdges> {
  static const _fade = 20.0;

  bool _before = false;
  bool _more = false;

  void _update(ScrollMetrics metrics) {
    final nextBefore = metrics.pixels > 1;
    final nextMore = metrics.pixels < metrics.maxScrollExtent - 1;
    if (nextBefore != _before || nextMore != _more) {
      setState(() {
        _before = nextBefore;
        _more = nextMore;
      });
    }
  }

  void _fromController() {
    final c = widget.controller;
    if (c != null && c.hasClients && c.position.hasContentDimensions) {
      _update(c.position);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_fromController);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fromController());
  }

  @override
  void didUpdateWidget(FadedEdges old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_fromController);
      widget.controller?.addListener(_fromController);
      WidgetsBinding.instance.addPostFrameCallback((_) => _fromController());
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_fromController);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final f = constraints.maxWidth.isFinite && constraints.maxWidth > 0
          ? (_fade / constraints.maxWidth).clamp(0.0, 0.2)
          : 0.05;
      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.horizontal) {
            _update(notification.metrics);
          }
          return false;
        },
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            if (notification.metrics.axis == Axis.horizontal) {
              _update(notification.metrics);
            }
            return false;
          },
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              colors: [
                if (_before)
                  const Color(0x00FFFFFF)
                else
                  const Color(0xFFFFFFFF),
                const Color(0xFFFFFFFF),
                const Color(0xFFFFFFFF),
                if (_more) const Color(0x00FFFFFF) else const Color(0xFFFFFFFF),
              ],
              stops: [0, f, 1 - f, 1],
            ).createShader(rect),
            child: widget.child,
          ),
        ),
      );
    },
  );
}

/// The widest a column of cards or sentences is drawn. Past this a line is too
/// long to read back from, and a row's button is nowhere near its words.
const double readableWidth = 760;

/// The same for a centred message (an empty list, a failure), whose lines start
/// in a different place each time and so have to be shorter still.
const double messageWidth = 480;

/// What is left either side of [content] in a space [width] across, for a
/// list that builds its rows as they are needed and so sets its own padding.
EdgeInsets readableMargin(double width, {double content = readableWidth}) =>
    EdgeInsets.symmetric(horizontal: math.max(0, width - content) / 2);

/// A `ListView` whose content stops at [width] and sits in the middle.
///
/// The list itself still fills the window, with the spare width taken up by its
/// padding. Narrowing the list instead would leave margins where a mouse wheel
/// does nothing, and put the scrollbar down the middle of a desktop window.
class ReadableList extends StatelessWidget {
  const ReadableList({
    required this.children,
    this.padding = EdgeInsets.zero,
    this.physics,
    this.width = readableWidth,
    super.key,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final ScrollPhysics? physics;

  /// [readableWidth] for one column of cards or words, `wideWidth` for a page
  /// that puts cards side by side.
  final double width;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return ListView(
        physics: physics,
        padding: padding + readableMargin(constraints.maxWidth, content: width),
        children: children,
      );
    },
  );
}

/// Caps and centres one block of a wider page, where the rest (a picture
/// across the top, say) goes edge to edge. For a whole screen, [ReadableList].
class ReadableBody extends StatelessWidget {
  const ReadableBody({
    required this.child,
    this.width = readableWidth,
    super.key,
  });

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

/// The app bar for a screen whose content is [ReadableList] or [ReadableBody].
///
/// Its title, arrow and buttons keep to the same column as what is under them.
/// Left to itself an app bar spreads to the edges, and on a desktop window the
/// title of a page was a hand's width away from the page. The bar's own colour
/// still goes the whole way across. On a phone it is an [AppBar] and nothing
/// more.
class ReadableAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ReadableAppBar({
    this.title,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.actions,
    this.bottom,
    this.width = readableWidth,
    super.key,
  });

  final Widget? title;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;

  /// How wide the content below is.
  final double width;

  // An app bar's own, rather than worked out here: it is how the scaffold knows
  // to ask the theme how tall the toolbar is.
  @override
  Size get preferredSize => AppBar(bottom: bottom).preferredSize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final margin = math.max(0.0, constraints.maxWidth - width) / 2;
      final leading =
          this.leading ??
          // Made here, because the one an app bar makes for itself sits in the
          // middle of whatever width it is given.
          (margin > 0 &&
                  automaticallyImplyLeading &&
                  (ModalRoute.canPopOf(context) ?? false)
              ? const BackButton()
              : null);
      return AppBar(
        automaticallyImplyLeading: automaticallyImplyLeading,
        leading: leading == null || margin == 0
            ? leading
            : Align(
                alignment: Alignment.centerRight,
                child: SizedBox(width: kToolbarHeight, child: leading),
              ),
        leadingWidth: margin == 0 ? null : margin + kToolbarHeight,
        titleSpacing: margin == 0 || leading != null ? null : margin + 16,
        title: title,
        actions: actions,
        actionsPadding: EdgeInsets.only(right: margin),
        bottom: bottom,
      );
    },
  );
}
