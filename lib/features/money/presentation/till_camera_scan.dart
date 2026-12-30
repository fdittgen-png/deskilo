// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4577 -- the phone's camera as the till's scanner, through G11's reader (#4360): every code read is handed to the
// till's own scan, the same path a hardware scanner's code takes, so a repeat adds one more and an unknown code is
// said in the till's words, here under the camera. It stays open for the next code; the same label seen again within
// a moment is one read. A camera that cannot start, or a device without one, is said in words.
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/scan/goods_camera_box.dart';
import '../../../core/scan/qr_scan_widget.dart';
import '../../../core/scan/scan_no_camera.dart';
import '../../../core/scan/scan_prefs.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_durations.dart';
import '../../../core/ui/open_modal.dart';
import 'till_state.dart';
import 'till_text.dart';

/// Opens the camera over the till's [onScan]; [state] says what the till made of the last code.
Future<void> showTillCameraScan(BuildContext context, {required Future<void> Function(String code) onScan, ValueListenable<TillState>? state}) =>
    showAppDialog<void>(context: context, builder: (_) => _TillCameraDialog(onScan: onScan, state: state));

class _TillCameraDialog extends ConsumerStatefulWidget {
  const _TillCameraDialog({required this.onScan, this.state});

  final Future<void> Function(String code) onScan;
  final ValueListenable<TillState>? state;

  @override
  ConsumerState<_TillCameraDialog> createState() => _TillCameraDialogState();
}

class _TillCameraDialogState extends ConsumerState<_TillCameraDialog> {
  final ValueNotifier<int> _reads = ValueNotifier(0);
  String? _lastCode;
  DateTime? _lastAt;

  @override
  void dispose() {
    _reads.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final how = ref.read(scanPrefsProvider).value?.confirm ?? ScanConfirm.vibrate; // empty-ok: the default confirmation until the device's own is read
    switch (how) {
      case ScanConfirm.vibrate:
        await HapticFeedback.mediumImpact();
      case ScanConfirm.click:
        await SystemSound.play(SystemSoundType.click);
      case ScanConfirm.none:
        break;
    }
  }

  void _onCode(String text) {
    final code = text.trim();
    if (code.isEmpty) return;
    final now = ref.read(realClockProvider).now();
    // the camera sees the same label in many frames: the same text within a moment is one read
    if (code == _lastCode && _lastAt != null && now.difference(_lastAt!) < AppDurations.scanRepeat) return;
    _lastCode = code;
    _lastAt = now;
    _reads.value++;
    unawaited(_confirm());
    unawaited(widget.onScan(code));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = widget.state;
    return AlertDialog(
      key: const ValueKey('till-camera-dialog'),
      title: Text(l10n.stockCameraTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (qrScanSupported)
              GoodsCameraBox(onCode: _onCode)
            else
              Text(scanNoCameraSentence(l10n), key: const ValueKey('till-camera-unavailable')),
            const SizedBox(height: AppSpacing.sm),
            ValueListenableBuilder<int>(
              valueListenable: _reads,
              builder: (context, reads, _) => Text(l10n.stockCameraCount(reads), key: const ValueKey('till-camera-count')),
            ),
            if (state != null)
              ValueListenableBuilder<TillState>(
                valueListenable: state,
                builder: (context, now, _) {
                  final problem = now.problem;
                  if (problem == null) return const SizedBox.shrink();
                  return Text(tillProblemText(l10n, problem), key: const ValueKey('till-camera-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error));
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const ValueKey('till-camera-close'), onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).closeButtonLabel)),
      ],
    );
  }
}
