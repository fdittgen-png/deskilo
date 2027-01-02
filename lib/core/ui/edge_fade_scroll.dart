// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../l10n/context_l10n.dart';
import '../motion/motion.dart';
import 'app_scroll_behavior.dart';
import 'mouse_presence.dart';

/// A horizontally scrolling row that SAYS it scrolls (#1184).
///
/// Four screens ended a filter row on a chip sliced in half by the
/// screen edge — Alerts, the Agenda, and the report editor twice. The
/// rows did scroll; nothing on them said so, and a bisected chip reads
/// as a rendering fault rather than as "there is more this way".
///
/// The answer is the one every platform uses: fade the content out at
/// the edge it continues past. It is unambiguous (a chip that dissolves
/// was clearly not meant to end there), it costs no room, and unlike an
/// arrow it does not need a hit target or a label.
///
/// The fade appears only on a side that actually has more — no fade at
/// rest on a row that fits, and none at the end once you have scrolled
/// there — so its presence is information rather than decoration.
///
/// #3611 — with a mouse, a fading side also carries an arrow that pages
/// the strip that way (a wheel scrolls a page down, not a strip
/// sideways), and the strip can be dragged.
///
/// A chip of the strip that gets chosen is brought into sight whole, by an arrow's width clear of both edges: neither
/// arrow lies over what was just picked, and a strip opens with its chosen chip on show.
class EdgeFadeScroll extends StatefulWidget {
  const EdgeFadeScroll({
    super.key,
    required Widget this.child,
    this.padding,
    this.controller,
  }) : builder = null;

  /// For a caller that builds its OWN scrollable — a lazy `ListView`
  /// over forty placeholder chips, say, where a `Row` would build all
  /// forty. The builder MUST attach the controller it is handed, or
  /// there are no metrics to fade from.
  const EdgeFadeScroll.around({
    super.key,
    required Widget Function(BuildContext, ScrollController) this.builder,
  })  : child = null,
        padding = null,
        controller = null;

  /// Usually a `Row` of chips.
  final Widget? child;

  final Widget Function(BuildContext, ScrollController)? builder;

  /// Inset for the content. The horizontal half also gives the last
  /// chip room to clear the edge instead of touching it.
  final EdgeInsetsGeometry? padding;

  final ScrollController? controller;

  /// How wide the dissolve is. Narrow enough not to grey a whole chip,
  /// wide enough to read as a fade rather than a hard crop.
  static const double fadeWidth = 24;

  /// The room an arrow takes at its edge, and so how far a chosen chip stands clear of the edge.
  static const double arrowWidth = 48;

  /// The share of the visible width one arrow press moves the strip:
  /// most of a view, so the chip cut at the edge stays in sight.
  static const double arrowPage = 0.8;

  @override
  State<EdgeFadeScroll> createState() => _EdgeFadeScrollState();
}

class _EdgeFadeScrollState extends State<EdgeFadeScroll> {
  late final ScrollController _controller =
      widget.controller ?? ScrollController();
  bool _more = false;
  bool _before = false;

  /// The strip moves in and out of the fade as one piece: built anew it would
  /// start again at its first chip, whatever had been brought into sight.
  final _strip = GlobalKey(debugLabel: 'edge-fade-strip');

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    // The first frame is the one that knows whether the row overflows:
    // before layout there are no metrics to ask.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sync();
      _showChosen(opening: true);
    });
  }

  @override
  void didUpdateWidget(EdgeFadeScroll old) {
    super.didUpdateWidget(old);
    // the chips come in with the strip: a choice made in one of them builds it again
    WidgetsBinding.instance.addPostFrameCallback((_) => _showChosen());
  }

  @override
  void dispose() {
    _controller.removeListener(_sync);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  /// The chosen chips as last seen, each by its key, or by its place where it has none.
  var _chosen = const <Object>{};

  /// Scrolls a chip chosen since the last look clear of the arrows; at once when the strip is [opening]. Only as far as
  /// it takes, and not at all while the strip is already on its way, as where its page centres the choice itself.
  void _showChosen({bool opening = false}) {
    if (!mounted) return;
    final chips = <Object, RenderObject>{};
    var place = 0;
    void look(Element at) {
      if (at.widget case final SelectableChipAttributes chip) {
        place++;
        if (at.findRenderObject() case final box? when chip.selected) chips[at.widget.key ?? place] = box;
      } else {
        at.visitChildElements(look);
      }
    }

    _strip.currentContext?.visitChildElements(look);
    final picked = chips.entries.where((chip) => !_chosen.contains(chip.key)).firstOrNull?.value;
    _chosen = chips.keys.toSet();
    if (picked == null || !_controller.hasClients || _controller.position.isScrollingNotifier.value) return;
    final position = _controller.position, view = RenderAbstractViewport.maybeOf(picked);
    if (view == null || !position.hasContentDimensions) return;
    final atStart = view.getOffsetToReveal(picked, 0).offset - EdgeFadeScroll.arrowWidth;
    final atEnd = view.getOffsetToReveal(picked, 1).offset + EdgeFadeScroll.arrowWidth;
    // a chip wider than the room between the arrows shows its beginning
    final wanted = position.pixels > atStart || atEnd > atStart ? atStart : math.max(position.pixels, atEnd);
    _scrollTo(wanted.clamp(position.minScrollExtent, position.maxScrollExtent), atOnce: opening);
  }

  /// Brings the strip to [target], gently unless it is to be [atOnce] or the person turned motion off.
  void _scrollTo(double target, {bool atOnce = false}) {
    if (target == _controller.position.pixels) return;
    final duration = motionDuration(context, MotionTokens.standard);
    if (atOnce || duration == Duration.zero) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(target, duration: duration, curve: MotionTokens.ease);
    }
  }

  void _sync() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    // A pixel of tolerance: a fractional overscroll at the end is not
    // "there is more", and a fade that flickers there is worse than no
    // fade at all.
    final more = position.pixels < position.maxScrollExtent - 1;
    final before = position.pixels > position.minScrollExtent + 1;
    if (more != _more || before != _before) {
      setState(() {
        _more = more;
        _before = before;
      });
    }
  }

  /// One arrow press: most of a view towards [forward], gently unless
  /// the person turned motion off.
  void _page({required bool forward}) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final step = position.viewportDimension * EdgeFadeScroll.arrowPage;
    _scrollTo((position.pixels + (forward ? step : -step))
        .clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final faded = _faded(context);
    return MousePresence(builder: (context, mouse, _) {
      final l10n = context.l10n;
      // The strip keeps its own constraints: the arrows lie over it,
      // they never resize or re-centre it. The Stack is there with or
      // without a mouse, so plugging one in keeps the strip's place.
      return Stack(
        fit: StackFit.passthrough,
        alignment: AlignmentDirectional.centerStart,
        children: [
          faded,
          if (mouse && _before)
            PositionedDirectional(
              start: 0,
              child: _Arrow(
                key: const ValueKey('edge-fade-back'),
                icon: Icons.chevron_left,
                tooltip: l10n.kitScrollBack,
                onPressed: () => _page(forward: false),
              ),
            ),
          if (mouse && _more)
            PositionedDirectional(
              end: 0,
              child: _Arrow(
                key: const ValueKey('edge-fade-forward'),
                icon: Icons.chevron_right,
                tooltip: l10n.kitScrollForward,
                onPressed: () => _page(forward: true),
              ),
            ),
        ],
      );
    });
  }

  Widget _faded(BuildContext context) {
    final scroll = NotificationListener<ScrollMetricsNotification>(
      key: _strip,
      // Fires when the CONTENT changes size — a filter that removes
      // chips can end the overflow without anybody scrolling.
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
        return false;
      },
      // A strip is the one place a mouse may drag (#3611).
      child: MouseDragStrip(
        child: widget.builder?.call(context, _controller) ??
            SingleChildScrollView(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              padding: widget.padding,
              child: widget.child,
            ),
      ),
    );
    if (!_more && !_before) return scroll;
    const fade = EdgeFadeScroll.fadeWidth;
    return ShaderMask(
      // dstIn keeps the child's colours and takes only the gradient's
      // alpha, so the chips fade into whatever is behind the row rather
      // than into a colour this widget would have to guess.
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final width = bounds.width;
        if (width <= 0) {
          return const LinearGradient(
            colors: [Colors.white, Colors.white],
          ).createShader(bounds);
        }
        final stop = (fade / width).clamp(0.0, 0.5);
        return LinearGradient(
          colors: [
            if (_before) Colors.transparent else Colors.white,
            Colors.white,
            Colors.white,
            if (_more) Colors.transparent else Colors.white,
          ],
          stops: [0, stop, 1 - stop, 1],
        ).createShader(bounds);
      },
      child: scroll,
    );
  }
}

/// A small round arrow over a fading edge, on the strip's own surface so
/// it reads above the chips it covers.
class _Arrow extends StatelessWidget {
  const _Arrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
      ),
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
}
