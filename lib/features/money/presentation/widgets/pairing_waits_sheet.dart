// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- this device's waits while it connects a board on its cable, in Settings › Devices under the boards on its
// cables: the board's answer to its check, the server's answer, and the board taking its code. They are kept on this
// device (a slow cable or network needs more), each a whole number of seconds within the range PairingWaits allows.
// #5125 -- below them, in their own group, the limits of the search for a board this device hosts that went away
// (usb_recovery_waits.dart): kept apart, since nobody waits on that search.
// #5127 -- then the waits for a board just written to say it works, and the days a backup left behind is kept
// (board_ready_waits.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/board_ready_waits.dart';
import '../../../../core/devices/pairing_waits.dart';
import '../../../../core/devices/usb_recovery_waits.dart';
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
    final searchRead = ref.watch(recoveryWaitsProvider);
    final readyRead = ref.watch(readyWaitsProvider);
    for (final r in [read, searchRead, readyRead]) {
      if (r.hasError && !r.hasValue) {
        return ReadFailureBanner(
          error: r.error!,
          onRetry: () => ref
            ..invalidate(pairingWaitsProvider)
            ..invalidate(recoveryWaitsProvider)
            ..invalidate(readyWaitsProvider),
        );
      }
    }
    final kept = read.value, search = searchRead.value, ready = readyRead.value;
    return TextButton(
      key: const ValueKey('devices-waits-open'),
      // a device read takes a moment: the sheet opens on what this device keeps, never on a guess
      onPressed: kept == null || search == null || ready == null
          ? null
          : () => showPairingWaits(context, kept, search, ready: ready),
      child: Text(context.l10n.devicesWaitsOpen),
    );
  }
}

String _label(AppLocalizations l10n, PairingWait w) => switch (w) {
  PairingWait.handshake => l10n.devicesWaitHandshake,
  PairingWait.reach => l10n.devicesWaitReach,
  PairingWait.claim => l10n.devicesWaitClaim,
};

/// The waits of this device in a form sheet, starting from [kept], and the search limits from [search].
@visibleForTesting
Future<void> showPairingWaits(BuildContext context, PairingWaits kept, RecoveryWaits search, {ReadyWaits? ready}) async {
  final l10n = context.l10n;
  await showScopedFormSheet(context, (ref) {
    final fields = FormControllers({
      for (final w in PairingWait.values) w.name: '${kept.seconds(w)}',
      ..._SearchGroup.initial(search),
      ..._ReadyGroup.initial(ready ?? ReadyWaits()),
    });
    final group = _SearchGroup(l10n, fields);
    final readyGroup = _ReadyGroup(l10n, fields);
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
        ...group.problems(),
        ...readyGroup.problems(),
      },
      onSubmit: () async {
        final waits = read(), searchWaits = group.read(), readyWaits = readyGroup.read();
        if (waits == null || searchWaits == null || readyWaits == null) return invalid;
        // a store that cannot keep them throws: the sheet says that failure and stays open (guardSubmit)
        await ref.read(pairingWaitsProvider.notifier).save(waits);
        await ref.read(recoveryWaitsProvider.notifier).save(searchWaits);
        await ref.read(readyWaitsProvider.notifier).save(readyWaits);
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
        const FormGap.large(),
        ...group.fields(context),
        const FormGap.large(),
        ...readyGroup.fields(context),
      ],
    );
  });
}

/// The search limits' group of the sheet: its fields, their problems and what they read as.
class _SearchGroup {
  _SearchGroup(this.l10n, this.controllers);

  final AppLocalizations l10n;
  final FormControllers controllers;

  static String _key(RecoveryWait w) => 'search-${w.name}';

  static Map<String, String> initial(RecoveryWaits search) => {
    for (final w in RecoveryWait.values) _key(w): '${search.value(w)}',
  };

  Map<RecoveryWait, String> _texts() => {for (final w in RecoveryWait.values) w: controllers.text(_key(w))};

  RecoveryWaits? read() => RecoveryWaits.parse(_texts());

  Map<String, String> problems() => {
    for (final MapEntry(key: w, value: p) in RecoveryWaits.check(_texts()).entries)
      _key(w): switch (p) {
        RecoveryWaitProblem.outOfRange => l10n.devicesSearchInvalid(w.min, w.max),
        RecoveryWaitProblem.shorterThanFirst => l10n.devicesSearchShorterThanFirst,
      },
  };

  String _label(RecoveryWait w) => switch (w) {
    RecoveryWait.first => l10n.devicesSearchFirst,
    RecoveryWait.longest => l10n.devicesSearchLongest,
    RecoveryWait.giveUp => l10n.devicesSearchGiveUp,
    RecoveryWait.hello => l10n.devicesSearchHello,
  };

  List<Widget> fields(BuildContext context) => [
    Text(l10n.devicesSearchTitle, style: Theme.of(context).textTheme.titleSmall),
    Text(l10n.devicesSearchHint),
    for (final w in RecoveryWait.values) ...[
      const FormGap(),
      AppTextField(
        key: ValueKey('devices-${_key(w)}'),
        controller: controllers[_key(w)],
        fieldKey: _key(w),
        label: _label(w),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        help: HelpDot(l10n.devicesWaitsTitle, anchor: HelpAnchor.settingsDevices),
      ),
    ],
  ];
}

/// #5127 -- the group of the waits for a board just written, and of the days a backup left behind is kept.
class _ReadyGroup {
  _ReadyGroup(this.l10n, this.controllers);

  final AppLocalizations l10n;
  final FormControllers controllers;

  static String _key(ReadyWait w) => 'ready-${w.name}';

  static Map<String, String> initial(ReadyWaits ready) => {for (final w in ReadyWait.values) _key(w): '${ready.seconds(w)}'};

  Map<ReadyWait, String> _texts() => {for (final w in ReadyWait.values) w: controllers.text(_key(w))};

  ReadyWaits? read() => ReadyWaits.parse(_texts());

  Map<String, String> problems() => {
    for (final w in ReadyWaits.check(_texts())) _key(w): l10n.devicesReadyInvalid(w.min, w.max),
  };

  String _label(ReadyWait w) => switch (w) {
    ReadyWait.hello => l10n.devicesReadyHello,
    ReadyWait.state => l10n.devicesReadyState,
    ReadyWait.ready => l10n.devicesReadyReady,
    ReadyWait.backupDays => l10n.devicesReadyBackupDays,
  };

  List<Widget> fields(BuildContext context) => [
    Text(l10n.devicesReadyTitle, style: Theme.of(context).textTheme.titleSmall),
    Text(l10n.devicesReadyHint),
    for (final w in ReadyWait.values) ...[
      const FormGap(),
      AppTextField(
        key: ValueKey('devices-${_key(w)}'),
        controller: controllers[_key(w)],
        fieldKey: _key(w),
        label: _label(w),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        help: HelpDot(l10n.devicesWaitsTitle, anchor: HelpAnchor.settingsDevices),
      ),
    ],
  ];
}
