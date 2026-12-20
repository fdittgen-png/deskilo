// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The badge reader of the wall tablet: a typed or wedge-scanned code, the camera's QR scan, or an RFID/NFC card. The
// place kiosk's sheet and the sessions' door check-in both read badges through it, so a badge works the same at both;
// it lives in core because two features share it.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../nfc/nfc_uid_reader.dart';
import '../theme/app_spacing.dart';
import '../trace/trace_logger.dart';
import '../ui/form_kit.dart';
import 'qr_scan_widget.dart';
import 'scan_camera_box.dart';
import 'scan_no_camera.dart';

/// The badge capture (0043 + 0046), embedded: type/scan the QR code, OR
/// tap an RFID/NFC card. When NFC is available a read session runs while
/// the sheet is open; the first tap fires [onCode] with the tag's
/// normalized UID. The code lives only here and dies with the sheet.
/// It fires once: the door screen gives each new badge a fresh capture
/// (a new key), which also restarts the card reader for the next person.
class BadgeCapture extends StatefulWidget {
  const BadgeCapture({
    super.key,
    required this.reader,
    required this.nfcEnabled,
    required this.scanBuilder,
    required this.l10n,
    required this.onCode,
    this.explainNoCamera = false,
  });

  final NfcUidReader reader;
  final bool nfcEnabled;

  /// Camera scanner embed, or null off-mobile (wedge scanners remain).
  final QrScanWidgetBuilder? scanBuilder;

  /// #814 — the browser build: no camera, and the sheet says so.
  final bool explainNoCamera;
  final AppLocalizations l10n;
  final ValueChanged<String> onCode;

  @override
  State<BadgeCapture> createState() => _BadgeCaptureState();
}

/// What the RFID path is doing, shown IN the sheet (field report: "the
/// RFID was not read" was undiagnosable at the wall — no NFC hardware,
/// NFC off in Android settings and a dead session all looked identical).
enum _NfcUiState { checking, reading, off, unsupported, failed, featureOff }

class _BadgeCaptureState extends State<BadgeCapture> {
  final _controller = TextEditingController();
  _NfcUiState _nfc = _NfcUiState.checking;
  bool _cameraReady = false;

  /// Whether the camera scanner is mounted. Field-proven root cause: on
  /// the wall tablet the RFID tap reads fine with NO camera streaming
  /// (Samsung camera/NFC coexistence) — so when NFC is ready the sheet
  /// opens in CARD mode and the QR camera is one tap away.
  bool _cameraMode = true;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    unawaited(_startReaders());
  }

  /// NFC first, camera second: the RFID reader-mode session must be
  /// registered before the camera pipeline spins up.
  Future<void> _startReaders() async {
    await _startNfc();
    if (mounted) setState(() => _cameraReady = true);
  }

  Future<void> _startNfc() async {
    if (!widget.nfcEnabled) {
      _showNfc(_NfcUiState.featureOff);
      return;
    }
    final status = await widget.reader.status();
    if (!mounted) return;
    if (status != NfcStatus.ready) {
      TraceLogger.instance.warn('kiosk', 'nfc not ready: ${status.name}');
      _showNfc(status == NfcStatus.off ? _NfcUiState.off : _NfcUiState.unsupported);
      return;
    }
    // Card mode: the tap path owns the sheet, the camera stays down.
    _showNfc(_NfcUiState.reading, cameraMode: false);
    final started = await widget.reader.startRead(onUid: _submit);
    if (!mounted || started) return;
    _showNfc(_NfcUiState.failed, cameraMode: true);
  }

  /// Shows what the card reader is doing, and whether the camera takes over; one place where the reader's state
  /// changes, so a late answer from the reader after the capture closed changes nothing.
  void _showNfc(_NfcUiState nfc, {bool? cameraMode}) {
    if (!mounted) return;
    setState(() {
      _nfc = nfc;
      _cameraMode = cameraMode ?? _cameraMode;
    });
  }

  void _submit(String value) {
    final code = value.trim();
    if (_done || !mounted || code.isEmpty) return;
    _done = true;
    widget.onCode(code);
  }

  @override
  void dispose() {
    unawaited(widget.reader.stop());
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final nfcProblem = switch (_nfc) {
      _NfcUiState.off => l10n.kioskNfcOff,
      _NfcUiState.unsupported => l10n.kioskNfcUnsupported,
      _NfcUiState.failed => l10n.kioskNfcFailed,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.kioskPresentBadge,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          _nfc == _NfcUiState.reading
              ? (l10n.kioskBadgeHintNfc)
              : (l10n.kioskBadgeHint),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_nfc == _NfcUiState.reading)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.md),
            child: Center(child: Icon(Icons.contactless_outlined, size: 44)),
          ),
        if (nfcProblem != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Row(
              key: const ValueKey('kiosk-nfc-status'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.mobile_off_outlined,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    nfcProblem,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        if (widget.scanBuilder == null && widget.explainNoCamera)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              scanNoCameraSentence(l10n),
              key: const ValueKey('kiosk-no-camera'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (widget.scanBuilder != null && _cameraReady && !_cameraMode)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: OutlinedButton.icon(
              key: const ValueKey('kiosk-scan-qr-button'),
              onPressed: () => setState(() => _cameraMode = true),
              icon: const Icon(Icons.qr_code_scanner_outlined),
              label: Text(l10n.kioskScanQr),
            ),
          ),
        if (widget.scanBuilder != null && _cameraReady && _cameraMode) ...[
          const SizedBox(height: AppSpacing.md),
          ScanCameraBox(
            cameraKey: const ValueKey('kiosk-badge-camera'),
            onCode: _submit,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('kiosk-badge-field'),
          controller: _controller,
          autofocus: widget.scanBuilder == null,
          obscureText: true,
          label: l10n.kioskBadgeFieldLabel,
          // Wedge scanners terminate with Enter — submit directly.
          onSubmitted: _submit,
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey('kiosk-badge-submit'),
          onPressed: () => _submit(_controller.text),
          child: Text(l10n.kioskBadgeConfirm),
        ),
      ],
    );
  }
}
