/// What the screens do with the room a desktop window has.
///
///  * [isWide] — whether this is a desktop window. The one question; every
///    piece below asks it, so a phone is never given half of this layout.
///  * [wideWidth] — how far a page of cards spreads before it stops.
///  * [CardColumns] — independent cards, side by side where there is room.
///  * [ButtonGroup] — buttons as wide as their words instead of their column.
///  * [ActionPage] — content with its buttons under it, not across the window's
///    bottom edge.
///  * [RowFill], [CappedWidth] — the same for one button or one block.
///  * [showSheet] — a sheet, or a dialog where there is no thumb to reach it.
///  * [Prose] — a sentence kept to a length the eye can come back from.
///
/// On anything narrower each of them is the plain column it replaces, built from
/// the same widgets in the same order, so dragging a window from one size to
/// the other keeps what was typed, opened and scrolled.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'rinse_kit.dart' show readableWidth;

/// Where the bar along the bottom becomes a rail down the side.
const desktopShellBreakpoint = 900.0;

/// Less than this and there is no room for a column of labelled places. A large
/// phone on its side is wide enough for the rail and nowhere near tall enough,
/// and it keeps the bar it has always had.
const _desktopShellMinHeight = 500.0;

bool isDesktopShell(Size window) =>
    window.width >= desktopShellBreakpoint &&
    window.height >= _desktopShellMinHeight;

/// Whether the window [context] is in has the desktop layout.
bool isWide(BuildContext context) => isDesktopShell(MediaQuery.sizeOf(context));

/// How wide a page of cards, tiles or columns is drawn.
///
/// The same on every such page, so that the title stays where it was when the
/// place changes. A page that is one column of words keeps to `readableWidth`.
const double wideWidth = 1500;

/// How wide a task of two panes is drawn: a form, or a reading beside what it
/// means. Wider, and its fields would be longer than anything typed in them.
const double twoPaneWidth = 1100;

/// A column narrower than this is a phone's, and squeezes what is in it.
const double _minColumn = 400;

/// Cards that do not depend on each other, in as many columns as fit.
///
/// Each goes to whichever column is shortest so far, which leaves no holes, and
/// reads roughly in the order given. Where that is not wanted — cards that open
/// and would send their neighbours to another column, or a pair of panes —
/// [columnOf] says which column each belongs in.
///
/// On a phone it is a column with [gap] between its children.
class CardColumns extends StatelessWidget {
  const CardColumns({
    required this.children,
    this.gap = 12,
    this.columnGap = 16,
    this.maxColumns = 3,
    this.minColumnWidth = _minColumn,
    this.columnOf,
    super.key,
  });

  /// Cards dealt out left to right, so that one growing moves only what is
  /// under it.
  const CardColumns.dealt({
    required this.children,
    this.gap = 12,
    this.columnGap = 16,
    this.maxColumns = 3,
    this.minColumnWidth = _minColumn,
    super.key,
  }) : columnOf = _deal;

  static int _deal(int index, int columns) => index % columns;

  final List<Widget> children;
  final double gap;
  final double columnGap;
  final int maxColumns;
  final double minColumnWidth;

  /// The column for the child at an index, given how many there are. Only asked
  /// when there is more than one.
  final int Function(int index, int columns)? columnOf;

  @override
  Widget build(BuildContext context) => _CardColumns(
    gap: gap,
    columnGap: columnGap,
    maxColumns: isWide(context) ? maxColumns : 1,
    // Larger letters need a wider column for the same words.
    minColumnWidth:
        minColumnWidth *
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
    columnOf: columnOf,
    children: [
      for (final child in children)
        // Tab goes through one card before it starts the next. Without this it
        // zigzags across whatever happens to be level.
        FocusTraversalGroup(key: child.key, child: child),
    ],
  );
}

class _CardColumns extends MultiChildRenderObjectWidget {
  const _CardColumns({
    required this.gap,
    required this.columnGap,
    required this.maxColumns,
    required this.minColumnWidth,
    required this.columnOf,
    required super.children,
  });

  final double gap;
  final double columnGap;
  final int maxColumns;
  final double minColumnWidth;
  final int Function(int index, int columns)? columnOf;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCardColumns(
    gap: gap,
    columnGap: columnGap,
    maxColumns: maxColumns,
    minColumnWidth: minColumnWidth,
    columnOf: columnOf,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCardColumns renderObject,
  ) => renderObject.update(
    gap: gap,
    columnGap: columnGap,
    maxColumns: maxColumns,
    minColumnWidth: minColumnWidth,
    columnOf: columnOf,
  );
}

class _CardColumnsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderCardColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardColumnsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardColumnsParentData> {
  _RenderCardColumns({
    required this.gap,
    required this.columnGap,
    required this.maxColumns,
    required this.minColumnWidth,
    required this.columnOf,
  });

  double gap;
  double columnGap;
  int maxColumns;
  double minColumnWidth;
  int Function(int index, int columns)? columnOf;

  void update({
    required double gap,
    required double columnGap,
    required int maxColumns,
    required double minColumnWidth,
    required int Function(int index, int columns)? columnOf,
  }) {
    this.gap = gap;
    this.columnGap = columnGap;
    this.maxColumns = maxColumns;
    this.minColumnWidth = minColumnWidth;
    this.columnOf = columnOf;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardColumnsParentData) {
      child.parentData = _CardColumnsParentData();
    }
  }

  Size _place(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) measure, {
    void Function(RenderBox child, Offset offset)? onPlaced,
  }) {
    final width = constraints.maxWidth;
    final fits = ((width + columnGap) / (minColumnWidth + columnGap)).floor();
    final columns = math.max(1, math.min(maxColumns, fits));
    final column = (width - columnGap * (columns - 1)) / columns;
    final inner = BoxConstraints.tightFor(width: column);
    final ends = List.filled(columns, 0.0);
    final started = List.filled(columns, false);

    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final size = measure(child, inner);
      var at = 0;
      if (columns > 1) {
        if (columnOf case final choose?) {
          at = choose(index, columns).clamp(0, columns - 1);
        } else {
          // Half a pixel is not shorter: cards of one height go left to right.
          for (var i = 1; i < columns; i++) {
            if (ends[i] < ends[at] - 0.5) at = i;
          }
        }
      }
      // A card with nothing to say takes up no gap among the columns. In the
      // one column it does, as the gaps written between cards always have.
      final counts = columns == 1 || size.height > 0;
      final top = ends[at] + (started[at] && counts ? gap : 0);
      onPlaced?.call(child, Offset(at * (column + columnGap), top));
      if (counts) {
        ends[at] = top + size.height;
        started[at] = true;
      }
      index++;
    }
    return constraints.constrain(Size(width, ends.reduce(math.max)));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _place(constraints, (child, inner) => child.getDryLayout(inner));

  @override
  void performLayout() {
    size = _place(
      constraints,
      (child, inner) {
        child.layout(inner, parentUsesSize: true);
        return child.size;
      },
      onPlaced: (child, offset) =>
          (child.parentData! as _CardColumnsParentData).offset = offset,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Buttons that fill their column under a thumb, and under a mouse pointer are
/// as wide as their labels and beside each other.
///
/// The children are bare buttons, the first the one most people want.
class ButtonGroup extends StatelessWidget {
  const ButtonGroup({
    required this.children,
    this.gap = 8,
    this.alignment = WrapAlignment.start,
    super.key,
  });

  final List<Widget> children;

  /// Between two of them on a phone.
  final double gap;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) => isWide(context)
      ? SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: alignment,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: children,
          ),
        )
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: children,
        );
}

/// A scrolling [body] with the [actions] for it underneath.
///
/// On a phone the buttons sit on the bottom edge, where the thumb is. In a tall
/// window that is a long way from a page that ends halfway down, so there they
/// follow the content, and only reach the bottom edge when it does.
///
/// A scrollable [body] has to shrink-wrap when [isWide] says so, or it takes the
/// whole height whatever is in it.
class ActionPage extends StatelessWidget {
  const ActionPage({
    required this.body,
    required this.actions,
    this.width = readableWidth,
    this.centered = false,
    super.key,
  });

  final Widget body;
  final List<Widget> actions;
  final double width;

  /// Whether a wide window shows it in the middle, as it does a message, and
  /// not from the top, as it does a list.
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return Align(
      alignment: centered ? Alignment.center : Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? width : double.infinity),
        child: Column(
          mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Flexible(fit: wide ? FlexFit.loose : FlexFit.tight, child: body),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// Keeps a paragraph to about seventy-five characters a line in a wide window.
/// It changes nothing on a phone, whose lines are shorter than that already.
class Prose extends StatelessWidget {
  const Prose({required this.child, super.key});

  final Text child;

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) return child;
    final size =
        child.style?.fontSize ??
        DefaultTextStyle.of(context).style.fontSize ??
        14;
    return Align(
      alignment: child.textAlign == TextAlign.center
          ? Alignment.topCenter
          : AlignmentDirectional.topStart,
      heightFactor: 1,
      child: ConstrainedBox(
        // Half the letter height is this typeface's average width.
        constraints: BoxConstraints(
          maxWidth: MediaQuery.textScalerOf(context).scale(size) * 37.5,
        ),
        child: child,
      ),
    );
  }
}

/// A button in a [Row] that takes what is left of it under a thumb, and is as
/// wide as its label in a wide window.
class RowFill extends StatelessWidget {
  const RowFill({required this.child, this.flex = 1, super.key});

  final Widget child;
  final int flex;

  @override
  Widget build(BuildContext context) => Flexible(
    flex: flex,
    fit: isWide(context) ? FlexFit.loose : FlexFit.tight,
    child: child,
  );
}

/// Stops one block of a wider page at [width], from the left, in a wide window:
/// a switch stays near its words, and a notice is not a banner.
class CappedWidth extends StatelessWidget {
  const CappedWidth({
    required this.child,
    this.width = readableWidth,
    super.key,
  });

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => isWide(context)
      ? Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: child,
          ),
        )
      : child;
}

/// A sheet from the bottom edge on a phone, where the thumb is, and a dialog in
/// the middle of a wide window, where the eyes are.
Future<T?> showSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool showDragHandle = false,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  double width = 560,
}) => isWide(context)
    ? showDialog<T>(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: SizedBox(
              width: width,
              child: Builder(builder: builder),
            ),
          ),
        ),
      )
    : showModalBottomSheet<T>(
        context: context,
        showDragHandle: showDragHandle,
        isScrollControlled: isScrollControlled,
        useSafeArea: useSafeArea,
        builder: builder,
      );
