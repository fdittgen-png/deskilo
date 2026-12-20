// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/nfc/nfc_uid_reader.dart';
import '../../../../core/scan/badge_capture.dart';
import '../../../../core/scan/qr_scan_widget.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../reservations/domain/booking_gate.dart';
import '../../../reservations/domain/space_act.dart';
import '../../../reservations/presentation/widgets/space_act_form.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../domain/kiosk_act.dart';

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
/// #622: the action + derived-period core lives in the shared
/// [SpaceActForm] — the app's scan flow shows the SAME form without
/// the badge, acting as the signed-in member.
Future<KioskActRequest?> showKioskActSheet(
  BuildContext context, {
  required String targetName,
  required BookingGranularity granularity,
  required DateTime now,
  required NfcUidReader reader,
  required bool nfcEnabled,
  QrScanWidgetBuilder? scanBuilder,
  BookingRefusal? Function(SpaceActChoice choice)? refusalOf,
  String Function(BookingRefusal refusal)? refusalTextOf,
  bool explainNoCamera = false,
}) =>
    showAppSheet<KioskActRequest>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _KioskActSheet(
        targetName: targetName,
        granularity: granularity,
        now: now,
        reader: reader,
        nfcEnabled: nfcEnabled,
        scanBuilder: scanBuilder,
        refusalOf: refusalOf,
        refusalTextOf: refusalTextOf,
        explainNoCamera: explainNoCamera,
      ),
    );

class _KioskActSheet extends ConsumerStatefulWidget {
  const _KioskActSheet({
    required this.targetName,
    required this.granularity,
    required this.now,
    required this.reader,
    required this.nfcEnabled,
    required this.scanBuilder,
    required this.refusalOf,
    required this.refusalTextOf,
    required this.explainNoCamera,
  });

  final String targetName;
  final BookingGranularity granularity;
  final DateTime now;
  final NfcUidReader reader;
  final bool nfcEnabled;
  final QrScanWidgetBuilder? scanBuilder;

  /// #814 — the booking gate; a refused window stops the badge.
  final BookingRefusal? Function(SpaceActChoice choice)? refusalOf;
  final String Function(BookingRefusal refusal)? refusalTextOf;

  /// #814 — the browser has no camera scanner; say so instead of
  /// silently dropping the box.
  final bool explainNoCamera;

  @override
  ConsumerState<_KioskActSheet> createState() => _KioskActSheetState();
}

class _KioskActSheetState extends ConsumerState<_KioskActSheet> {
  /// The shared form holds the action + window state; the badge reads
  /// it at completion time.
  final _form = GlobalKey<SpaceActFormState>();

  /// The badge arrived — the sheet's ONE exit. Everything the screen
  /// needs to act rides along; no further confirmation follows.
  void _onBadge(String token) {
    final code = token.trim();
    if (code.isEmpty) return;
    final choice = _form.currentState?.choice;
    if (choice == null) return;
    // #814 — a refused window never reaches the server: the sheet already
    // names the reason under the period; the badge only repeats it.
    final refusal = _form.currentState?.refusal;
    if (refusal != null) {
      final l10n = context.l10n;
      AppSnack.error(
        context,
        widget.refusalTextOf?.call(refusal) ??
            (l10n.bookingGateBlocked),
      );
      return;
    }
    Navigator.of(context).pop((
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
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return SingleChildScrollView(
      // One tall surface on a small kiosk screen: scrolls, never clips.
      child: SheetShell(
        title: widget.targetName,
        children: [
          // The shared action + derived-period core (#529/#622), with
          // the kiosk's historical widget keys.
          SpaceActForm(
            key: _form,
            keyPrefix: 'kiosk',
            granularity: widget.granularity,
            windows: ref.read(bookingWindowsProvider),
            now: widget.now,
            refusalOf: widget.refusalOf,
            refusalTextOf: widget.refusalTextOf,
          ),
          const Divider(height: 24),
          // The badge completes the act DIRECTLY — no continue button,
          // no confirm dialog after.
          BadgeCapture(
            reader: widget.reader,
            nfcEnabled: widget.nfcEnabled,
            scanBuilder: widget.scanBuilder,
            explainNoCamera: widget.explainNoCamera,
            l10n: l10n,
            onCode: _onBadge,
          ),
        ],
      ),
    );
  }
}
