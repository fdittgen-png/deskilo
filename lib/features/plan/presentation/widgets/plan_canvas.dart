// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/canvas_controls.dart';
import '../../../reservations/domain/seat_state_logic.dart';
import '../../domain/desk.dart';
import '../../domain/floor_plan.dart';
import '../../domain/office.dart';
import '../../domain/seat.dart';
import 'floor_plan_painter.dart';
import 'plan_paint_helpers.dart' show gridRectToPx;

export 'decor_palette_sheet.dart' show decorKindLabel, decorOrImageName, pickDecorKind, selectedDecorOf;

/// Geometry of the read-only plan canvases — ONE source of truth for the
/// numbers plan_screen, reserve_screen and the editor used to re-declare
/// ("matches the live plan's"). The zoom limits and pan margin live on
/// [CanvasControls] (its defaults) so the buttons and the viewer can never
/// drift apart.
abstract final class PlanCanvasMetrics {
  /// Cell size of the live plan in px (denser than print).
  static const double cellSize = 14;

  /// Grid cells per canvas side.
  static const int cells = 120;

  /// The unscaled canvas size.
  static const Size size = Size(cells * cellSize, cells * cellSize);
}

/// The shared read-only floor-plan canvas: [FloorPlanPainter] inside an
/// [InteractiveViewer] with cell-resolved seat taps and the [CanvasControls]
/// overlay (zoom buttons, scrollbars, auto-fit to the plan's used bounds).
///
/// Used by the Plan tab and the Reserve hub — formerly two mirrored private
/// classes (`_LivePlanCanvas` / `_ReservePlanCanvas`). The only per-surface
/// differences are [paintKey] (pinned by tests) and whether a
/// [highlightedSeatId] ring is shown (calendar jump, Plan tab only).
class PlanCanvas extends StatefulWidget {
  const PlanCanvas({
    super.key,
    required this.paintKey,
    required this.plan,
    // #1289 — the workspace's own office fills; empty is the product's.
    this.officePalette = const [],
    required this.seatStates,
    this.seatDayPhases = const {},
    this.seatDaySegments = const {},
    required this.seatLabels,
    required this.onSeatTap,
    this.onSpaceDoubleTap,
    this.highlightedSeatId,
    this.highlightedDeskId,
    this.highlightedOfficeId,
    this.highlightLevel = false,
    this.onlineSeatIds = const {},
    this.presentSeatIds = const {},
    this.deskOpacity = 1,
    this.spaceOverlays = const {},
    this.background,
    this.images = const {},
    this.seatPhotos = const {},
    this.singleRoomByLevel = false,
    this.coveredCorner = Size.zero,
  });

  /// See [CanvasControls.coveredCorner]: what floats over the top right corner.
  final Size coveredCorner;

  /// #1273 — see [FloorPlanPainter.singleRoomByLevel].
  final bool singleRoomByLevel;

  /// Key of the [CustomPaint] — the tests' canvas handle
  /// (`reserve-plan-canvas` on the hub, `kiosk-plan-canvas` at the kiosk).
  final Key paintKey;

  final FloorPlan plan;

  /// #1289 — the workspace's own office fills, empty for the product's.
  final List<Color> officePalette;
  final Map<String, SeatState> seatStates;

  /// The browsed day's per-seat phase rings (#575).
  final Map<String, SeatDayPhase> seatDayPhases;

  /// #903 — the day's taken stretches per seat; the painter divides a
  /// part-booked seat along them.
  final Map<String, List<SeatDaySegment>> seatDaySegments;
  final Map<String, String> seatLabels;


  /// Whole-space overlays (#462) — see [FloorPlanPainter.spaceOverlays].
  final Map<String, ({SeatState state, String label})> spaceOverlays;
  final ValueChanged<Seat> onSeatTap;

  /// Double tap = whole-space intent (field request): the resolved desk
  /// and office under the tapped cell — both null means the open floor
  /// (the level). Null disables the double-tap recognizer entirely, so
  /// surfaces without whole-space booking keep instant single taps
  /// (a registered double-tap recognizer delays them by design).
  final void Function(Desk? desk, Office? office)? onSpaceDoubleTap;

  /// Seat ringed by the painter after a calendar jump (#182).
  final String? highlightedSeatId;

  /// #576 — space highlight passthrough (table / office / whole floor).
  final String? highlightedDeskId;
  final String? highlightedOfficeId;
  final bool highlightLevel;

  /// Seats whose occupant is online (presence dot).
  final Set<String> onlineSeatIds;

  /// The seats whose person is there now; see [FloorPlanPainter.presentSeatIds].
  final Set<String> presentSeatIds;

  /// Desk fill opacity 0..1 (0040).
  final double deskOpacity;

  /// Level background image (0036), painted behind the grid.
  final ui.Image? background;

  /// Illustration images (0037): id → decoded bitmap.
  final Map<String, ui.Image> images;

  /// Occupant profile photos (#618): seat id → decoded marker bitmap;
  /// seats absent here keep the initial marker.
  final Map<String, ui.Image> seatPhotos;

  @override
  State<PlanCanvas> createState() => _PlanCanvasState();
}

class _PlanCanvasState extends State<PlanCanvas>
    with SingleTickerProviderStateMixin {
  final _viewTransform = TransformationController();

  /// #611 — drives the seat state-colour lerp. Rests at 1 (the final
  /// colours); a detected state diff restarts it from 0, so it only
  /// ever ticks briefly after an actual change.
  late final AnimationController _stateFade = AnimationController(
    vsync: this,
    value: 1,
    duration: MotionTokens.standard,
  );

  /// The pre-change states of ONLY the seats whose state just changed —
  /// the painter lerps these toward the current map.
  Map<String, SeatState>? _previousSeatStates;

  /// The smallest scale of the plan: the one that shows the whole floor where that is below the usual one.
  double _minScale = CanvasControls.defaultMinScale;

  /// The rooms and tables this person may book as a whole here.
  Set<String> get _bookableWholes => {
    if (widget.onSpaceDoubleTap != null) ...[
      for (final office in widget.plan.offices)
        if (office.bookableAsWhole) office.id,
      for (final desk in widget.plan.desks)
        if (desk.bookableAsWhole) desk.id,
    ],
  };

  /// Opens the room or the table [id] as the double touch on it does, for a person who cannot aim at it.
  void _openWhole(String id) {
    final desk = widget.plan.desks.where((d) => d.id == id).firstOrNull;
    final office = widget.plan.offices.where((o) => o.id == (desk?.officeId ?? id)).firstOrNull;
    widget.onSpaceDoubleTap?.call(desk, office);
  }

  /// A single touch on a bookable room without seats says how it is booked. A room with seats says nothing: there a
  /// touch beside a seat is a missed seat.
  void _tellHowToBook(Office? office) {
    if (office == null || !_bookableWholes.contains(office.id)) return;
    final desks = {for (final d in widget.plan.desks) if (d.officeId == office.id) d.id};
    if (widget.plan.seats.any((s) => desks.contains(s.deskId))) return;
    AppSnack.info(context, context.l10n.planRoomTapHint(office.name), replace: true);
  }

  @override
  void didUpdateWidget(PlanCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.seatStates, widget.seatStates)) return;
    // Diff bound to seats present in BOTH maps: a level switch swaps the
    // whole id set and must not animate anything.
    final changed = <String, SeatState>{
      for (final entry in oldWidget.seatStates.entries)
        if (widget.seatStates.containsKey(entry.key) &&
            widget.seatStates[entry.key] != entry.value)
          entry.key: entry.value,
    };
    if (changed.isEmpty) return;
    final duration = motionDuration(context, MotionTokens.standard);
    if (duration == Duration.zero) {
      _previousSeatStates = null;
      _stateFade.value = 1;
      return;
    }
    _previousSeatStates = changed;
    _stateFade.duration = duration;
    _stateFade.forward(from: 0);
  }

  @override
  void dispose() {
    _stateFade.dispose();
    _viewTransform.dispose();
    super.dispose();
  }

  /// "A1 · occupied — Ana": name, localized state, occupant when shown.
  /// Composed here because the painter has no l10n (#402).
  Map<String, String> _semanticLabels(BuildContext context) {
    final l10n = context.l10n;
    String stateName(SeatState? state) => switch (state) {
          SeatState.reserved => l10n.a11ySeatReserved,
          SeatState.occupied => l10n.a11ySeatOccupied,
          SeatState.mine => l10n.a11ySeatMine,
          SeatState.blocked => l10n.a11ySeatBlocked,
          SeatState.free || null => l10n.a11ySeatFree,
        };
    final wholes = _bookableWholes;
    return {
      for (final office in widget.plan.offices)
        if (wholes.contains(office.id)) office.id: l10n.planSpaceBookSemantics(office.name),
      for (final desk in widget.plan.desks)
        if (wholes.contains(desk.id)) desk.id: l10n.planSpaceBookSemantics(desk.name),
      for (final seat in widget.plan.seats)
        seat.id: [
          seat.name,
          if (widget.presentSeatIds.contains(seat.id))
            l10n.a11ySeatMinePresent
          else
            stateName(widget.seatStates[seat.id]),
          if ((widget.seatLabels[seat.id] ?? '').isNotEmpty)
            widget.seatLabels[seat.id]!,
        ].join(' · '),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        InteractiveViewer(
          transformationController: _viewTransform,
          constrained: false,
          minScale: _minScale,
          maxScale: CanvasControls.defaultMaxScale,
          // UNBOUNDED pan (field report): the auto-fit centres a SMALL
          // level by translating beyond any finite margin — the first
          // finger-pan then made InteractiveViewer clamp the transform,
          // snapping the plan to the left edge and locking horizontal
          // movement. Fit, reset and the scrollbars keep the user
          // oriented; the viewer must never fight the fit.
          boundaryMargin: const EdgeInsets.all(double.infinity),
          child: GestureDetector(
            // #1235 — the recognizer's own semantics node covered the
            // whole plan with a tap action and no name: a screen reader
            // announced an anonymous button the size of the office. The
            // painter below emits ONE named node per seat, with its own
            // tap, which is the thing a reader should land on.
            excludeFromSemantics: true,
            onTapUp: (details) {
              const cell = PlanCanvasMetrics.cellSize;
              final x = (details.localPosition.dx / cell).floor();
              final y = (details.localPosition.dy / cell).floor();
              final seat = widget.plan.seatAtCell(x, y) ??
                  _seatNear(details.localPosition);
              if (seat != null) return widget.onSeatTap(seat);
              _tellHowToBook(widget.plan.officeAtCell(x, y));
            },
            onDoubleTapDown: widget.onSpaceDoubleTap == null
                ? null
                : (details) {
                    const cell = PlanCanvasMetrics.cellSize;
                    final x = (details.localPosition.dx / cell).floor();
                    final y = (details.localPosition.dy / cell).floor();
                    widget.onSpaceDoubleTap!(
                      widget.plan.deskAtCell(x, y),
                      widget.plan.officeAtCell(x, y),
                    );
                  },
            // The down handler carries the position; this registers the
            // recognizer.
            onDoubleTap: widget.onSpaceDoubleTap == null ? null : () {},
            // #611 — the AnimatedBuilder only re-renders while the
            // brief state-colour lerp runs; at rest it costs nothing.
            child: AnimatedBuilder(
              animation: Listenable.merge([_stateFade, _viewTransform]),
              builder: (context, _) => CustomPaint(
              key: widget.paintKey,
              size: PlanCanvasMetrics.size,
              painter: FloorPlanPainter(
                plan: widget.plan,
                officePalette: widget.officePalette,
                singleRoomByLevel: widget.singleRoomByLevel,
                cellSize: PlanCanvasMetrics.cellSize,
                colorScheme: Theme.of(context).colorScheme,
                brightness: Theme.of(context).brightness,
                seatStates: widget.seatStates,
                labelScale: _viewTransform.value.getMaxScaleOnAxis(),
                identifierStyle: Theme.of(context).textTheme.labelSmall?.apply(
                    fontSizeFactor: MediaQuery.textScalerOf(context).scale(1)),
                seatDaySegments: widget.seatDaySegments,
                previousSeatStates: _previousSeatStates,
                seatStateLerp:
                    MotionTokens.ease.transform(_stateFade.value),
                seatDayPhases: widget.seatDayPhases,
                seatLabels: widget.seatLabels,
                spaceOverlays: widget.spaceOverlays,
                semanticLabels: _semanticLabels(context),
                semanticsDirection: Directionality.of(context),
                onSeatSemanticTap: widget.onSeatTap,
                semanticObjectIds: _bookableWholes,
                onObjectSemanticTap: widget.onSpaceDoubleTap == null ? null : _openWhole,
                seatTouchSide: _touchSide,
                highlightedSeatId: widget.highlightedSeatId,
                highlightedDeskId: widget.highlightedDeskId,
                highlightedOfficeId: widget.highlightedOfficeId,
                highlightLevel: widget.highlightLevel,
                onlineSeatIds: widget.onlineSeatIds,
                presentSeatIds: widget.presentSeatIds,
                deskOpacity: widget.deskOpacity,
                background: widget.background,
                images: widget.images,
                seatPhotos: widget.seatPhotos,
              ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: CanvasControls(
            controller: _viewTransform,
            contentSize: PlanCanvasMetrics.size,
            fitBounds: fitRectFromCells(
              widget.plan.usedBounds,
              PlanCanvasMetrics.cellSize,
            ),
            fitKey: widget.plan.levelId,
            onMinScale: (scale) {
              if (scale != _minScale) setState(() => _minScale = scale);
            },
            scrollbarsOnlyWhenNeeded: true,
            coveredCorner: widget.coveredCorner,
          ),
        ),
      ],
    );
  }

  /// #3817 — 48 dp on screen in canvas pixels, at the current zoom (the
  /// x scale: getMaxScaleOnAxis also reads the unscaled z axis).
  double get _touchSide {
    final scale = _viewTransform.value.entry(0, 0);
    return scale <= 0 ? 0 : kMinInteractiveDimension / scale;
  }

  /// #3817 — a tap beside a small seat, inside the 48 dp its finger area
  /// reaches on screen (the same area its semantics node has): the
  /// nearest such seat.
  Seat? _seatNear(Offset at) {
    final reach = _touchSide;
    Seat? best;
    var bestDistance = double.infinity;
    for (final seat in widget.plan.seats) {
      final area = seatTouchRect(
        gridRectToPx(seat.footprint, PlanCanvasMetrics.cellSize),
        reach,
      );
      if (!area.contains(at)) continue;
      final distance = (area.center - at).distanceSquared;
      if (distance < bestDistance) {
        best = seat;
        bestDistance = distance;
      }
    }
    return best;
  }
}
