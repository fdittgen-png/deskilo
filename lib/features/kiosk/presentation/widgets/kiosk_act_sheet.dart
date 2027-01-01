// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/nfc/nfc_uid_reader.dart';
import '../../../../core/scan/badge_capture.dart';
import '../../../../core/scan/qr_scan_widget.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../reservations/domain/booking_gate.dart';
import '../../../reservations/domain/space_act.dart';
import '../../../reservations/presentation/widgets/space_act_form.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../domain/form_patience.dart';
import '../../domain/kiosk_act.dart';
import 'left_alone.dart';

/// Everything one badge presentation carries out of the sheet: the
/// action, the window it books (ignored for check-out), whether a
/// begun reservation starts checked in, and the badge token itself.
typedef KioskActRequest = ({
  KioskAction action,
  DateTime start,
  DateTime end,
  bool checkInNow,
  String badgeToken,
});

/// How the sheet takes a badge: the NFC [reader] and whether it is on, the camera where the device has one, and whether
/// to say that the browser has none instead of silently dropping the box (#814).
typedef KioskBadgeInput = ({
  NfcUidReader reader,
  bool nfcEnabled,
  QrScanWidgetBuilder? scanBuilder,
  bool explainNoCamera,
});

/// THE kiosk sheet (field report: "far too long, too complicated"):
/// ONE surface instead of three. Tap a seat → this sheet opens with
/// **Check in** preselected, the period ALREADY DERIVED from the
/// workspace settings (granularity + working hours, clamped to now),
/// the rule it derives from spelled out, and the badge reader LIVE at
/// the bottom. The happy path is exactly two operations: tap the seat,
/// present the badge. Switching to Reserve / Check out, or another
/// period, is one optional tap each — and the badge always completes
/// the act immediately; there is no separate confirm step.
///
/// #5852 — [act] does it while the sheet stays, and answers with what was
/// done or with the refusal in words. A refusal is told in the sheet, with
/// everything still chosen, and the badge is asked for again. The sheet
/// closes once it is done, and by itself when nobody is there any more; a
/// refusal that comes after somebody closed it is told on the wall.
///
/// #622: the action + derived-period core lives in the shared
/// [SpaceActForm] — the app's scan flow shows the SAME form without
/// the badge, acting as the signed-in member.
Future<(KioskActRequest, T)?> showKioskActSheet<T extends Object>(
  BuildContext context, {
  required String targetName,
  required BookingGranularity granularity,
  required KioskBadgeInput badge,
  BookingRefusal? Function(SpaceActChoice choice)? refusalOf,
  String Function(BookingRefusal refusal)? refusalTextOf,
  required Future<(T?, String? refused)> Function(KioskActRequest request) act,
}) async {
  (KioskActRequest, T)? done;
  Future<String?>? answer;
  var waiting = false;
  Future<String?> actOn(KioskActRequest request) async {
    waiting = true;
    final (did, refused) = await act(request);
    waiting = false;
    if (did != null) done = (request, did);
    return refused;
  }

  await showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _KioskActSheet(
      targetName: targetName,
      granularity: granularity,
      badge: badge,
      refusalOf: refusalOf,
      refusalTextOf: refusalTextOf,
      act: (request) => answer = actOn(request),
    ),
  );
  final untold = waiting;
  final refused = await answer;
  if (untold && refused != null && context.mounted) AppSnack.error(context, refused, replace: true);
  return done;
}

class _KioskActSheet extends ConsumerStatefulWidget {
  const _KioskActSheet({
    required this.targetName,
    required this.granularity,
    required this.badge,
    required this.refusalOf,
    required this.refusalTextOf,
    required this.act,
  });

  final String targetName;
  final BookingGranularity granularity;
  final KioskBadgeInput badge;

  /// #814 — the booking gate; a refused window stops the badge.
  final BookingRefusal? Function(SpaceActChoice choice)? refusalOf;
  final String Function(BookingRefusal refusal)? refusalTextOf;

  /// Does what the badge asks for; the refusal in words, or null when it is done.
  final Future<String?> Function(KioskActRequest request) act;

  @override
  ConsumerState<_KioskActSheet> createState() => _KioskActSheetState();
}

class _KioskActSheetState extends ConsumerState<_KioskActSheet> {
  /// The shared form holds the action + window state; the badge reads
  /// it at completion time.
  final _form = GlobalKey<SpaceActFormState>();

  /// How often the badge was asked for: each time it is a new reader, which holds nothing of the badge before.
  int _asked = 0;

  /// Whether the answer to a badge is on its way.
  bool _acting = false;

  /// Why the last badge did nothing.
  String? _refused;

  /// Asks for the badge again, with [refused] as the reason.
  void _askAgain([String? refused]) => setState(() {
    _asked++;
    _acting = false;
    _refused = refused;
  });

  /// Closes the sheet, whatever was opened over it.
  void _close() {
    final sheet = ModalRoute.of(context);
    Navigator.of(context)
      ..popUntil((route) => route == sheet)
      ..pop();
  }

  /// The badge arrived — everything the screen needs to act rides along;
  /// no further confirmation follows.
  Future<void> _onBadge(String token) async {
    final code = token.trim();
    final form = _form.currentState;
    if (code.isEmpty || form == null || _acting) return;
    // the time shown was over: the form names the next one, and the badge says yes to that
    if (form.follow()) return _askAgain();
    final choice = form.choice;
    // #814 — a refused window never reaches the server: the sheet already
    // names the reason under the period; the badge only repeats it.
    if (form.refusal case final refusal?) {
      AppSnack.error(context, widget.refusalTextOf?.call(refusal) ?? context.l10n.bookingGateBlocked);
      return _askAgain();
    }
    setState(() {
      _acting = true;
      _refused = null;
    });
    final refused = await widget.act((
      action: switch (choice.action) {
        SpaceAction.checkIn => KioskAction.checkIn,
        SpaceAction.reserve => KioskAction.reserve,
        SpaceAction.checkOut => KioskAction.checkOut,
      },
      start: choice.start,
      end: choice.end,
      checkInNow: choice.checkInNow,
      badgeToken: code,
    ));
    if (!mounted) return;
    refused == null ? _close() : _askAgain(refused);
  }

  @override
  Widget build(BuildContext context) => LeftAlone(
    patience: FormPatience.of(ref.watch(activeSettingsProvider)),
    paused: _acting,
    onLeft: _close,
    child: SingleChildScrollView(
      // One tall surface on a small kiosk screen: scrolls, never clips.
      child: SheetShell(
        title: widget.targetName,
        children: [
          // The shared action + derived-period core (#529/#622), with
          // the kiosk's historical widget keys.
          AbsorbPointer(
            absorbing: _acting,
            child: SpaceActForm(
              key: _form,
              keyPrefix: 'kiosk',
              granularity: widget.granularity,
              windows: ref.read(bookingWindowsProvider),
              clock: ref.watch(clockProvider),
              refusalOf: widget.refusalOf,
              refusalTextOf: widget.refusalTextOf,
            ),
          ),
          const Divider(height: 24),
          if (_refused case final refused?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Semantics(
                liveRegion: true,
                child: InlineBanner(
                  key: const ValueKey('kiosk-badge-refused'),
                  icon: Icons.error_outline,
                  text: refused,
                ),
              ),
            ),
          // The badge completes the act DIRECTLY — no continue button,
          // no confirm dialog after.
          if (_acting)
            const Padding(padding: AppSpacing.lgAll, child: LoadingView())
          else
            BadgeCapture(
              key: ValueKey('kiosk-badge-$_asked'),
              reader: widget.badge.reader,
              nfcEnabled: widget.badge.nfcEnabled,
              scanBuilder: widget.badge.scanBuilder,
              explainNoCamera: widget.badge.explainNoCamera,
              l10n: context.l10n,
              onCode: (token) => unawaited(_onBadge(token)),
            ),
        ],
      ),
    ),
  );
}
