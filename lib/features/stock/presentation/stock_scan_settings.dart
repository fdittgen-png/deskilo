// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4359 (G10) -- the scanner's two device settings, in Stock settings: the longest gap between two keys of one
// scan and what ends the code. They are kept on this device (one handheld types faster than another); whether a
// business uses a scanner at all, and whether a repeated scan adds one or asks, are the business's own settings.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/scan/scan_detector.dart';
import '../../../core/scan/scan_prefs.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import 'stock_scan_hint.dart';

class StockScanSettings extends ConsumerStatefulWidget {
  const StockScanSettings({super.key});

  @override
  ConsumerState<StockScanSettings> createState() => _StockScanSettingsState();
}

class _StockScanSettingsState extends ConsumerState<StockScanSettings> {
  final _interval = TextEditingController();
  ScanTerminator? _terminator;
  ScanConfirm? _confirm;
  String? _error;
  bool _seeded = false;

  @override
  void dispose() {
    _interval.dispose();
    super.dispose();
  }

  /// Whether what is on the card differs from what the device keeps.
  bool _changedFrom(ScanPrefs stored) =>
      _interval.text.trim() != '${stored.intervalMs}' ||
      (_terminator ?? stored.terminator) != stored.terminator ||
      (_confirm ?? stored.confirm) != stored.confirm;

  Future<void> _save(ScanPrefs current) async {
    final l10n = context.l10n;
    final ms = int.tryParse(_interval.text.trim());
    if (ms == null || ms < ScanPrefs.minIntervalMs || ms > ScanPrefs.maxIntervalMs) {
      setState(() => _error = l10n.stockScanIntervalInvalid);
      return;
    }
    setState(() => _error = null);
    await ref.read(scanPrefsProvider.notifier).save(current.copyWith(intervalMs: ms, terminator: _terminator, confirm: _confirm));
    if (mounted) AppSnack.success(context, l10n.stockScanSaved); // #4646 names what was saved
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #4649 -- a failed read of the device's scanner settings says so, with Try again; never an empty card
    final read = ref.watch(scanPrefsProvider);
    if (read.hasError && !read.hasValue) {
      return ReadFailureBanner(error: read.error!, onRetry: () => ref.invalidate(scanPrefsProvider));
    }
    final prefs = read.value;
    if (prefs == null) return const SizedBox.shrink(); // a device read takes a moment: nothing is shown until it lands
    if (!_seeded) {
      _seeded = true;
      _interval.text = '${prefs.intervalMs}';
      _terminator = prefs.terminator;
      _confirm = prefs.confirm;
    }
    String label(ScanTerminator t) => switch (t) {
      ScanTerminator.either => l10n.stockScanTerminatorEither,
      ScanTerminator.enter => l10n.stockScanTerminatorEnter,
      ScanTerminator.tab => l10n.stockScanTerminatorTab,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const StockScanHint(),
        const FormGap(),
        AppTextField(
          key: const ValueKey('stock-scan-interval'),
          controller: _interval,
          fieldKey: 'interval',
          label: l10n.stockScanInterval,
          error: _error,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const FormGap(),
        AppDropdownField<ScanTerminator>(
          key: const ValueKey('stock-scan-terminator'),
          label: l10n.stockScanTerminator,
          value: _terminator ?? prefs.terminator,
          items: [for (final t in ScanTerminator.values) (t, label(t))],
          onChanged: (v) => setState(() => _terminator = v),
        ),
        const FormGap(),
        AppDropdownField<ScanConfirm>(
          key: const ValueKey('stock-scan-confirm'),
          label: l10n.stockScanConfirm,
          value: _confirm ?? prefs.confirm,
          items: [
            (ScanConfirm.none, l10n.stockScanConfirmNone),
            (ScanConfirm.vibrate, l10n.stockScanConfirmVibrate),
            (ScanConfirm.click, l10n.stockScanConfirmClick),
          ],
          onChanged: (v) => setState(() => _confirm = v),
        ),
        const FormGap(),
        // #4646 -- offered only when something differs from what this device keeps
        Align(
          alignment: Alignment.centerLeft,
          child: ListenableBuilder(
            listenable: _interval,
            builder: (context, _) => FilledButton(
              key: const ValueKey('stock-scan-save'),
              onPressed: _changedFrom(prefs) ? () => _save(prefs) : null,
              child: Text(l10n.stockScanSave),
            ),
          ),
        ),
      ],
    );
  }
}
