// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- this device's waits while it connects a board on its cable, in Settings › Devices under the boards on its
// cables: the board's answer to its check, the server's answer, and the board taking its code. They are kept on this
// device (a slow cable or network needs more), each a whole number of seconds within the range PairingWaits allows.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/pairing_waits.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';

/// Opens the waits of this device once they are read; a failed read says so, with Try again.
class PairingWaitsButton extends ConsumerWidget {
  const PairingWaitsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(pairingWaitsProvider);
    if (read.hasError && !read.hasValue) {
      return ReadFailureBanner(error: read.error!, onRetry: () => ref.invalidate(pairingWaitsProvider));
    }
    final kept = read.value;
    return TextButton(
      key: const ValueKey('devices-waits-open'),
      // a device read takes a moment: the sheet opens on what this device keeps, never on a guess
      onPressed: kept == null ? null : () => showPairingWaits(context, kept),
      child: Text(context.l10n.devicesWaitsOpen),
    );
  }
}

String _label(AppLocalizations l10n, PairingWait w) => switch (w) {
  PairingWait.handshake => l10n.devicesWaitHandshake,
  PairingWait.reach => l10n.devicesWaitReach,
  PairingWait.claim => l10n.devicesWaitClaim,
};

/// The waits of this device in a form sheet, starting from [kept].
@visibleForTesting
Future<void> showPairingWaits(BuildContext context, PairingWaits kept) async {
  final l10n = context.l10n;
  await showScopedFormSheet(context, (ref) {
    final fields = FormControllers({for (final w in PairingWait.values) w.name: '${kept.seconds(w)}'});
    PairingWaits? read() => PairingWaits.parse({for (final w in PairingWait.values) w: fields.text(w.name)});
    final invalid = l10n.devicesWaitsInvalid(PairingWaits.minSeconds, PairingWaits.maxSeconds);
    return AppFormSheet(
      title: l10n.devicesWaitsTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('devices-waits-save'),
      onDispose: fields.dispose,
      validate: () => {
        for (final w in PairingWait.values)
          if (!PairingWaits.fits(fields.text(w.name))) w.name: invalid,
      },
      onSubmit: () async {
        final waits = read();
        if (waits == null) return invalid;
        // a store that cannot keep them throws: the sheet says that failure and stays open (guardSubmit)
        await ref.read(pairingWaitsProvider.notifier).save(waits);
        if (ref.context.mounted) AppSnack.success(ref.context, l10n.devicesWaitsSaved);
        return null;
      },
      builder: (context, refresh) => [
        Text(l10n.devicesWaitsHint),
        for (final w in PairingWait.values) ...[
          const FormGap(),
          AppTextField(
            key: ValueKey('devices-wait-${w.name}'),
            controller: fields[w.name],
            fieldKey: w.name,
            label: _label(l10n, w),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            help: HelpDot(l10n.devicesWaitsTitle, anchor: HelpAnchor.settingsDevices),
          ),
        ],
      ],
    );
  });
}
