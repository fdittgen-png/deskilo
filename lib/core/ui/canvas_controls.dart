// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/motion.dart';
import 'canvas_fit.dart';
import 'canvas_scrollbar.dart';
import 'canvas_zoom_cluster.dart';

export 'canvas_fit.dart';

/// Zoom buttons + draggable scrollbars overlaid on an [InteractiveViewer]
/// that shares [controller]. Drop it in a Stack ABOVE the viewer, filling the
/// same box. [contentSize] is the child's unscaled size and [boundaryMargin]
/// mirrors the viewer's, so the scrollbars span exactly the pannable extent.
///
/// #1183 — below this canvas height, the zoom cluster lies down. Three
/// 40 dp buttons plus two dividers are 122 dp tall; a canvas under
/// roughly three times that has no room to spend on a column of them.
const double _shortCanvas = 380;

/// The viewer keeps its native pinch-zoom / drag-pan; this adds the discrete
/// controls desktop users expect and a visible sense of position.
class CanvasControls extends StatefulWidget {
  const CanvasControls({
    super.key,
    required this.controller,
    required this.contentSize,
    this.minScale = defaultMinScale,
    this.maxScale = defaultMaxScale,
    this.boundaryMargin = defaultBoundaryMargin,
    this.zoomStep = 1.4,
    this.fitBounds,
    this.fitKey,
    this.scrollbarsOnlyWhenNeeded = false,
    this.coveredCorner = Size.zero,
    this.onMinScale,
  });

  /// Canonical zoom limits and pan margin of every plan canvas (live plan,
  /// Reserve hub, editor). The paired [InteractiveViewer] must use the same
  /// values — reference these instead of re-declaring the numbers.
  static const double defaultMinScale = 0.4;
  static const double defaultMaxScale = 3;

  /// How far the fit itself may go down: a wide floor on a phone needs less than [defaultMinScale] to be seen whole.
  static const double fitFloor = 0.05;
  static const double defaultBoundaryMargin = 200;

  /// The automatic fit may zoom this many times past [maxScale] so a small
  /// plan fills the room it is given.
  static const double autoFitCeilingFactor = 2;

  /// Told the smallest scale of this canvas after each fit, for the paired [InteractiveViewer]: [minScale], or the scale
  /// of the fit where that is smaller.
  final ValueChanged<double>? onMinScale;

  final TransformationController controller;
  final Size contentSize;
  final double minScale;
  final double maxScale;
  final double boundaryMargin;

  /// Multiplier applied per zoom-in tap (its inverse for zoom-out).
  final double zoomStep;

  /// Content-pixel rectangle to auto-fit to the viewport on first layout,
  /// on a [fitKey] change (a new level) and on a viewport change (rotation).
  /// The reset button also re-fits to it. Null = no auto-fit (identity).
  final Rect? fitBounds;

  /// Identity of what [fitBounds] describes (e.g. the level id): the auto-fit
  /// runs once per key, so panning/zooming — or editing the same level — is
  /// never yanked back, but switching levels re-fits.
  final String? fitKey;

  /// #4822 — a read-only plan shows a scrollbar only on an axis where part
  /// of [fitBounds] lies outside the view: a fitted plan has nothing to
  /// scroll to, and a bar under it read as "this plan is too wide". The
  /// editor keeps both bars, since there the empty canvas is room to draw.
  final bool scrollbarsOnlyWhenNeeded;

  /// The room another control takes in the top right corner of the canvas (the
  /// floor choice of Reserve). The fit keeps [fitBounds] clear of it, as of the
  /// zoom buttons, and runs again when it changes.
  final Size coveredCorner;

  @override
  State<CanvasControls> createState() => _CanvasControlsState();
}

class _CanvasControlsState extends State<CanvasControls>
    with SingleTickerProviderStateMixin {
  static const double _thickness = 8;
  static const double _minThumb = 24;

  /// How far the zoom buttons stand from the right and the bottom edge.
  static const double _clusterInset = _thickness + 8;

  /// The (fitKey, viewport) the auto-fit last ran for — so it fires once per
  /// level and again on rotation, but not on every rebuild.
  String? _fittedKey;
  Size? _fittedViewport;
  Size? _fittedCorner;

  /// #611 — the zoom buttons and the reset glide the shared transform to
  /// its target instead of jumping. Finite; gestures interrupt it.
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: MotionTokens.emphasized,
  );
  Matrix4Tween? _glideTween;

  /// #1090 — ONE eased view of [_glide], for the widget's whole life.
  /// A `CurvedAnimation` registers a status listener on its parent in
  /// its constructor and removes it only in `dispose()`, so building one
  /// inside the per-frame listener left a listener behind on every frame
  /// of every glide — permanently, and growing with each zoom.
  late final CurvedAnimation _glideCurve =
      CurvedAnimation(parent: _glide, curve: MotionTokens.ease);

  @override
  void initState() {
    super.initState();
    _glide.addListener(() {
      final tween = _glideTween;
      if (tween == null) return;
      widget.controller.value = tween.evaluate(_glideCurve);
    });
  }

  @override
  void dispose() {
    _glideCurve.dispose();
    _glide.dispose();
    super.dispose();
  }

  /// Applies [target] to the shared transform: eased over the motion
  /// duration, or instantly when motion is off ([motionDuration] zero)
  /// or the change must not animate (initial auto-fit).
  void _applyTransform(Matrix4 target, {bool animate = true}) {
    _glide.stop();
    final duration =
        animate ? motionDuration(context, MotionTokens.emphasized) : Duration.zero;
    if (duration == Duration.zero) {
      _glideTween = null;
      widget.controller.value = target;
      return;
    }
    _glideTween =
        Matrix4Tween(begin: widget.controller.value.clone(), end: target);
    _glide.duration = duration;
    _glide.forward(from: 0);
  }

  /// #4822 — the x scale. getMaxScaleOnAxis also reads the unscaled z
  /// axis, so a plan fitted below 1:1 (a phone) read as 1: the bars and
  /// the zoom steps worked from a window smaller than the one on screen.
  /// The scale of the last fit; null before the first.
  double? _fitted;

  /// The smallest scale a person can reach: what shows the whole drawing stays within reach.
  double get _minScale => math.min(widget.minScale, _fitted ?? widget.minScale);

  double _scaleOf(Matrix4 m) => m.entry(0, 0);

  Offset _sceneTopLeft(Matrix4 m) {
    final s = _scaleOf(m);
    final t = m.getTranslation();
    return Offset(-t.x / s, -t.y / s);
  }

  Size _sceneSpan() => Size(
        widget.contentSize.width + widget.boundaryMargin * 2,
        widget.contentSize.height + widget.boundaryMargin * 2,
      );

  Matrix4 _matrixFor(double scale, Offset topLeft, Size viewport) {
    final windowW = viewport.width / scale;
    final windowH = viewport.height / scale;
    final minX = -widget.boundaryMargin;
    final maxX = widget.contentSize.width + widget.boundaryMargin - windowW;
    final minY = -widget.boundaryMargin;
    final maxY = widget.contentSize.height + widget.boundaryMargin - windowH;
    // A window LARGER than the pannable span CENTRES the content on
    // that axis (field report): pinning to the min edge made the +/−
    // buttons jump a small, fit-centred level to the left border.
    final x = maxX < minX
        ? (widget.contentSize.width - windowW) / 2
        : topLeft.dx.clamp(minX, maxX);
    final y = maxY < minY
        ? (widget.contentSize.height - windowH) / 2
        : topLeft.dy.clamp(minY, maxY);
    return Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(-x * scale, -y * scale, 0);
  }

  void _zoomAround(double factor, Offset viewportPoint, Size viewport) {
    final old = _scaleOf(widget.controller.value);
    final next = (old * factor).clamp(_minScale, widget.maxScale);
    if (next == old) return;
    final anchorScene = widget.controller.toScene(viewportPoint);
    final topLeft =
        anchorScene - Offset(viewportPoint.dx, viewportPoint.dy) / next;
    _applyTransform(_matrixFor(next, topLeft, viewport));
  }

  /// Reset = fit the content bounds when known, else identity.
  void _reset(Size viewport) {
    if (widget.fitBounds != null) {
      _applyFit(widget.fitBounds!, viewport, animate: true);
    } else {
      _applyTransform(_matrixFor(1, Offset.zero, viewport));
    }
  }

  /// Where the zoom buttons stand in [viewport].
  Rect _clusterRect(Size viewport, {required bool horizontal}) {
    final size = CanvasZoomCluster.sizeOf(horizontal: horizontal);
    return Rect.fromLTWH(
      viewport.width - _clusterInset - size.width,
      viewport.height - _clusterInset - size.height,
      size.width,
      size.height,
    );
  }

  /// The scale that shows [bounds] whole in [area] with a little breathing
  /// room.
  double _fitScale(Rect bounds, Rect area) {
    const pad = 0.92;
    final scale = math.min(
      area.width / bounds.width,
      area.height / bounds.height,
    );
    // A small plan in a tall viewport fills it: the automatic fit may go
    // beyond the manual zoom ceiling, which still limits pinching.
    return (scale * pad).clamp(
      CanvasControls.fitFloor,
      widget.maxScale * CanvasControls.autoFitCeilingFactor,
    );
  }

  /// The part of [viewport] to fit [bounds] into, clear of the zoom buttons
  /// and of [CanvasControls.coveredCorner].
  Rect _fitArea(Rect bounds, Size viewport, {required bool horizontal}) {
    final corner = widget.coveredCorner;
    return clearFitArea(viewport, bounds.size, [
      _clusterRect(viewport, horizontal: horizontal),
      if (!corner.isEmpty)
        Rect.fromLTWH(viewport.width - corner.width, 0, corner.width, corner.height),
    ], (area) => _fitScale(bounds, area));
  }

  /// Whether the zoom buttons lie side by side. A tall canvas stacks them; a
  /// short one lays them down (#1183), unless a stack still fits under the
  /// covered corner and shows the drawing clearly larger, as on a small phone.
  bool _clusterLies(Size viewport) {
    if (viewport.height >= _shortCanvas) return false;
    final bounds = widget.fitBounds;
    if (bounds == null || bounds.isEmpty) return true;
    final stacked = _clusterRect(viewport, horizontal: false);
    if (stacked.top < widget.coveredCorner.height) return true;
    double scale({required bool horizontal}) =>
        _fitScale(bounds, _fitArea(bounds, viewport, horizontal: horizontal));
    return scale(horizontal: false) <= scale(horizontal: true) * 1.1;
  }

  /// Scale [bounds] (content px) to fill the part of the viewport that no
  /// control covers, with a little breathing room, centred — "size the office to the screen". Not clamped to the pan
  /// bounds so a small office can sit dead-centre. [animate] glides there
  /// (reset button); the initial auto-fit lands instantly — motion must
  /// explain a change, and "the level appeared" is not one.
  void _applyFit(Rect bounds, Size viewport, {bool animate = false}) {
    if (bounds.width <= 0 || bounds.height <= 0) return;
    final area =
        _fitArea(bounds, viewport, horizontal: _clusterLies(viewport));
    final fitted = _fitScale(bounds, area);
    _fitted = fitted;
    widget.onMinScale?.call(_minScale);
    final topLeft = bounds.center - area.center / fitted;
    _applyTransform(
      Matrix4.diagonal3Values(fitted, fitted, 1)
        ..setTranslationRaw(-topLeft.dx * fitted, -topLeft.dy * fitted, 0),
      animate: animate,
    );
  }

  /// Fires the auto-fit once per (fitKey, viewport, covered corner). Called from build; it
  /// latches synchronously (no setState) and schedules the transform for the
  /// next frame, when the viewer is laid out.
  void _maybeFit(Size viewport) {
    final bounds = widget.fitBounds;
    if (bounds == null || viewport.isEmpty) return;
    final corner = widget.coveredCorner;
    if (widget.fitKey == _fittedKey &&
        viewport == _fittedViewport &&
        corner == _fittedCorner) {
      return;
    }
    _fittedKey = widget.fitKey;
    _fittedViewport = viewport;
    _fittedCorner = corner;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _applyFit(bounds, viewport);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final controller = widget.controller;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        _maybeFit(viewport);
        final center = Offset(viewport.width / 2, viewport.height / 2);
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final scale = _scaleOf(controller.value);
            final tl = _sceneTopLeft(controller.value);
            final span = _sceneSpan();
            final windowW = viewport.width / scale;
            final windowH = viewport.height / scale;

            // #1583 — a track is the viewport minus the other bar and
            // the gutter, and a canvas can be handed LESS room than
            // those two take: a panel mid-collapse, the frame before a
            // sheet settles, a zero-height slot. The subtraction then
            // goes negative and `_Scrollbar` asserts on a SizedBox of
            // minus sixteen. A track with no room is zero long, which
            // is also the length at which `_thumb` stops drawing.
            final hTrack = math.max(0.0, viewport.width - _thickness - 8);
            final vTrack = math.max(0.0, viewport.height - _thickness - 8);

            final hThumb = _thumb(
              track: hTrack,
              start: tl.dx - (-widget.boundaryMargin),
              window: windowW,
              span: span.width,
            );
            final vThumb = _thumb(
              track: vTrack,
              start: tl.dy - (-widget.boundaryMargin),
              window: windowH,
              span: span.height,
            );

            final (showH, showV) = _barsNeeded(tl, windowW, windowH);
            return Stack(
              children: [
                if (showH)
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: CanvasScrollbar(
                    horizontal: true,
                    trackLength: hTrack,
                    thickness: _thickness,
                    thumbStart: hThumb.$1,
                    thumbLength: hThumb.$2,
                    color: scheme.onSurfaceVariant,
                    onDrag: (delta) {
                      _glide.stop(); // a drag interrupts a zoom glide
                      final ds = delta / hTrack * span.width;
                      controller.value = _matrixFor(
                        scale,
                        Offset(tl.dx + ds, tl.dy),
                        viewport,
                      );
                    },
                  ),
                ),
                if (showV)
                Positioned(
                  top: 0,
                  right: 0,
                  child: CanvasScrollbar(
                    horizontal: false,
                    trackLength: vTrack,
                    thickness: _thickness,
                    thumbStart: vThumb.$1,
                    thumbLength: vThumb.$2,
                    color: scheme.onSurfaceVariant,
                    onDrag: (delta) {
                      _glide.stop(); // a drag interrupts a zoom glide
                      final ds = delta / vTrack * span.height;
                      controller.value = _matrixFor(
                        scale,
                        Offset(tl.dx, tl.dy + ds),
                        viewport,
                      );
                    },
                  ),
                ),
                Positioned(
                  right: _clusterInset,
                  bottom: _clusterInset,
                  child: CanvasZoomCluster(
                    // #1183 — sideways the canvas is about 280 dp tall,
                    // and a 122 dp stack of buttons anchored to the
                    // bottom ran off the top of it: the + and − were
                    // clipped away and only the recentre button
                    // survived, which reads as "this canvas cannot
                    // zoom". Laid out along the long axis instead, all
                    // three fit.
                    horizontal: _clusterLies(viewport),
                    onIn: () => _zoomAround(widget.zoomStep, center, viewport),
                    onOut: () =>
                        _zoomAround(1 / widget.zoomStep, center, viewport),
                    onReset: () => _reset(viewport),
                    atMax: scale >= widget.maxScale - 1e-6,
                    atMin: scale <= _minScale + 1e-6,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Which bars to draw for the visible scene window starting at [topLeft].
  (bool, bool) _barsNeeded(Offset topLeft, double windowW, double windowH) {
    final bounds = widget.fitBounds;
    if (!widget.scrollbarsOnlyWhenNeeded || bounds == null) return (true, true);
    const slack = 0.5;
    return (
      bounds.left < topLeft.dx - slack ||
          bounds.right > topLeft.dx + windowW + slack,
      bounds.top < topLeft.dy - slack ||
          bounds.bottom > topLeft.dy + windowH + slack,
    );
  }

  (double, double) _thumb({
    required double track,
    required double start,
    required double window,
    required double span,
  }) {
    if (span <= 0) return (0, track);
    // #1135 — `clamp` THROWS when the lower bound exceeds the upper, and
    // a track shorter than the minimum thumb is exactly that. It happens
    // on a narrow canvas and on the frame where the track is still being
    // laid out, and the field trace caught it twice:
    //
    //   ERROR flutter: Invalid argument(s): 24.0
    //     #0 double.clamp  #1 _CanvasControlsState._thumb (:317)
    //
    // A track that cannot hold a thumb gets one the length of the track.
    if (track <= _minThumb) return (0, track);
    final len = (window / span * track).clamp(_minThumb, track);
    final maxStart = track - len;
    final pos =
        (start / span * track).clamp(0.0, maxStart <= 0 ? 0.0 : maxStart);
    return (pos, len);
  }
}
