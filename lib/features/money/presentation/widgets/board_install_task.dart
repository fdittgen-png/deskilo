// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- Settings › Devices: a board on this computer's cable installed from the app, without a script. The person
// picks the package files (install.json and its images) and the board model, says what the board is for, the language
// of its screen and up to three Wi-Fi networks; the server and its public key are those of the installation the app is
// signed in to. Each step is shown while it runs, and whatever stops the install is said in words: a package for another
// board, a board that does not answer, a write that does not read back (the board is then not restarted on it).
// What the task holds and does is its form (BoardInstallForm); this file shows it.
// #5127 -- the same task updates and repairs a board (its package and model only), says the backup taken first and
// what becomes of it, shows the chip read, asks which model a shared chip is, names each wait after the restart, and
// offers to resume a write that stopped on this port.
// #5257 -- an update or a repair whose package lays the board's memory out anew offers Install in its place (the task
// closes with that answer and the panel opens it); an install that would remove what the board holds asks first. With a
// board's backup ([BoardInstallTask.kept]) it puts back what the board held, and asks for nothing else.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/board_ready_waits.dart';
import '../../../../core/devices/board_setup.dart';
import '../../../../core/devices/device_code.dart' show BoardProfile;
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_install_journal.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/board_install_providers.dart';
import '../../providers/usb_link_providers.dart';
import 'board_install_form.dart';
import 'board_install_texts.dart';
import 'board_model_question.dart';

/// The revisions settings are written with stay below this, so the board holds one as a whole number.
const _revisionSpace = 1000000000;

/// The install task for the board at the port [path]; #5127: or its update or repair, per [action].
class BoardInstallTask extends ConsumerStatefulWidget {
  const BoardInstallTask({super.key, required this.path, this.action = BoardAction.install, this.kept});

  final String path;
  final BoardAction action;

  /// #5257 -- the write a restore undoes, with the backup it took; null for every other action.
  final BoardInstallRecord? kept;

  @override
  ConsumerState<BoardInstallTask> createState() => _BoardInstallTaskState();
}

class _BoardInstallTaskState extends ConsumerState<BoardInstallTask> {
  late final _form = BoardInstallForm(
    path: widget.path,
    action: widget.action,
    // a new revision each time settings are written: the board says it back once it is ready on them
    revision: ref.read(realClockProvider).now().millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond % _revisionSpace + 1,
  );

  @override
  void initState() {
    super.initState();
    if (ref.read(boardInstallerProvider) case final installer?) unawaited(_form.look(installer));
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _form, builder: (context, _) => _shown(context));

  Widget _shown(BuildContext context) {
    final l10n = context.l10n;
    final form = _form;
    final target = ref.watch(boardInstallTargetProvider);
    final installer = ref.watch(boardInstallerProvider);
    final appLanguage = Localizations.localeOf(context).languageCode;
    final language = form.language ?? (_languages(l10n).containsKey(appLanguage) ? appLanguage : 'en');
    final install = widget.action == BoardAction.install;
    final waits = ref.watch(readyWaitsProvider).value;
    final kept = widget.kept;
    return PopScope(
      // a board half written is not left behind by a stray Back: the install runs to its end or its refusal
      canPop: !form.busy,
      child: SheetShell(
        title: _actionLabel(l10n, widget.action),
        children: [
          Row(children: [
            Expanded(child: Text(_intro(context))),
            HelpDot(l10n.boardInstallOpen, anchor: HelpAnchor.settingsDevicesInstall),
          ]),
          if (kept == null) ...[
            const FormGap.small(),
            Text(l10n.boardSetupBackupNote, key: const ValueKey('board-install-backup-note')),
            const FormGap(),
            ..._packageFields(context),
            const FormGap(),
            ..._boardFields(context, language, install: install),
          ],
          if (install) ...[
            const FormGap.large(),
            ..._networkFields(context),
            const FormGap(),
            Text(
              target == null ? l10n.boardInstallNoServer : l10n.boardInstallServer(target.server),
              key: const ValueKey('board-install-server'),
            ),
          ],
          const FormGap(),
          if (form.chip case final chip?) Text(boardChipText(l10n, chip), key: const ValueKey('board-install-chip')),
          ..._status(context, waits),
          if (kept == null) ..._notes(l10n),
          const FormGap(),
          _actions(l10n, installer, target, language),
        ],
      ),
    );
  }

  /// A write that stopped on this port is resumed here (a restore is not: it begins again).
  bool get _resumes => widget.kept == null && _form.unfinished != null;

  /// What a write leaves to know: what the board held stays kept until it works, and that an earlier write stopped.
  List<Widget> _notes(AppLocalizations l10n) => [
    if (_form.done && !_form.followed) ...[
      const FormGap.small(),
      Text(l10n.boardSetupProofNote, key: const ValueKey('board-install-proof-note')),
    ],
    if (_resumes && !_form.busy) ...[
      const FormGap(),
      Text(l10n.boardSetupUnfinished, key: const ValueKey('board-install-unfinished')),
    ],
  ];

  Widget _actions(AppLocalizations l10n, BoardInstaller? installer, BoardInstallTarget? target, String language) {
    final form = _form;
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: AppSpacing.sm,
      children: [
        if (_resumes && installer != null)
          TextButton(
            key: const ValueKey('board-install-start-again'),
            onPressed: form.busy ? null : () => form.startAgain(installer),
            child: Text(l10n.boardSetupStartAgain),
          ),
        if (form.installInstead)
          TextButton(
            key: const ValueKey('board-install-instead'),
            onPressed: () => Navigator.of(context).pop(BoardAction.install),
            child: Text(l10n.boardSetupInstallInstead),
          ),
        FilledButton(
          key: const ValueKey('board-install-start'),
          onPressed: form.busy || form.done || (widget.action == BoardAction.install && target == null) || installer == null
              ? null
              : () => _start(installer, target, language),
          child: Text(switch (widget.action) {
            _ when _resumes => l10n.boardSetupResume,
            BoardAction.install || BoardAction.configure => l10n.boardInstallStart,
            final action => _actionLabel(l10n, action),
          }),
        ),
      ],
    );
  }

  Future<void> _start(BoardInstaller installer, BoardInstallTarget? target, String language) {
    final BoardWriteQuestions ask = (
      model: (models, chip) => askBoardModel(context, models, chip, named: _form.model),
      erase: (held) => askBoardErase(context, unknown: held.unknown),
      payment: ref.read(boardPaymentProvider),
    );
    if (widget.kept case final kept?) return _form.restore(installer, kept, ask);
    final known = ref.read(usbLinkHostProvider).boards[widget.path]?.hello?.firmware;
    return _form.install(target, installer, language, knownVersion: known, ask: ask);
  }

  String _intro(BuildContext context) => _introOf(context.l10n, switch (widget.kept?.backupAt) {
    final at? => businessClockFormatOf(context).datesAndTime(DateShape.date, at),
    null => '—',
  });

  String _introOf(AppLocalizations l10n, String when) => switch (widget.action) {
    BoardAction.restore => l10n.boardSetupRestoreIntro(widget.path, widget.kept?.version ?? '—', when),
    BoardAction.update => l10n.boardSetupUpdateIntro(widget.path),
    BoardAction.repair => l10n.boardSetupRepairIntro(widget.path),
    BoardAction.install || BoardAction.configure => l10n.boardInstallIntro(widget.path),
  };

  /// The package: the button that picks it, and what was picked or why it is not taken.
  List<Widget> _packageFields(BuildContext context) {
    final l10n = context.l10n;
    final form = _form;
    final problem = switch (form.packageRefused) {
      final refused? => firmwarePackageRefusalText(l10n, refused),
      null when form.packageMissing => l10n.boardInstallPackageRequired,
      null => null,
    };
    return [
      OutlinedButton(
        key: const ValueKey('board-install-pick'),
        onPressed: form.busy ? null : () => form.pick(ref.read(boardPackageProvider)),
        child: Text(l10n.boardInstallPick),
      ),
      const FormGap.small(),
      Text(
        switch ((form.package, problem)) {
          (_, final String said) => said,
          (final FirmwarePackageFiles p, null) => l10n.boardInstallPackage(p.package.version, p.package.profile),
          _ => l10n.boardInstallPickHelper,
        },
        key: const ValueKey('board-install-package'),
        style: problem == null ? null : TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ];
  }

  /// The board: its model, and for an install its use and the language of its screen.
  List<Widget> _boardFields(BuildContext context, String language, {required bool install}) {
    final l10n = context.l10n;
    final form = _form;
    final open = !form.busy;
    return [
      AppDropdownField<BoardProfile>(
        key: const ValueKey('board-install-model'),
        label: l10n.boardInstallModel,
        helper: l10n.boardInstallModelHelper,
        error: form.modelMissing ? l10n.boardInstallModelRequired : null,
        value: form.model,
        items: [for (final p in BoardProfile.values) (p, p.model)],
        itemKey: (p) => ValueKey('board-install-model-${p.name}'),
        onChanged: open ? form.chooseModel : null,
      ),
      if (install) ...[
      const FormGap(),
      AppDropdownField<BoardRole>(
        key: const ValueKey('board-install-role'),
        label: l10n.boardInstallRole,
        value: form.role,
        items: [for (final r in BoardRole.values) (r, boardRoleText(l10n, r))],
        onChanged: open ? form.chooseRole : null,
      ),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('board-install-language'),
        label: l10n.boardInstallLanguage,
        value: language,
        items: [for (final MapEntry(:key, :value) in _languages(l10n).entries) (key, value)],
        onChanged: open ? form.chooseLanguage : null,
      ),
      ],
    ];
  }

  /// The Wi-Fi networks, a name and a password each, in the order the board tries them.
  List<Widget> _networkFields(BuildContext context) {
    final l10n = context.l10n;
    final form = _form;
    final problem = form.settingsProblem;
    return [
      Text(l10n.boardInstallNetworks, style: Theme.of(context).textTheme.titleSmall),
      for (var i = 0; i < boardInstallNetworks; i++) ...[
        const FormGap.small(),
        AppTextField(
          key: ValueKey('board-install-network-$i'),
          controller: form.names[i],
          label: l10n.boardInstallNetworkName('${i + 1}'),
          error: i == 0 && problem != null ? (boardSettingsProblemText(l10n, problem) ?? l10n.boardInstallFailed) : null,
          enabled: !form.busy,
          onChanged: (_) => form.networkEdited(),
        ),
        const FormGap.small(),
        AppTextField(
          key: ValueKey('board-install-password-$i'),
          controller: form.passwords[i],
          label: l10n.boardInstallNetworkPassword('${i + 1}'),
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          enabled: !form.busy,
          onChanged: (_) => form.networkEdited(),
        ),
      ],
    ];
  }

  /// Where the install is, or why it stopped.
  List<Widget> _status(BuildContext context, ReadyWaits? waits) {
    final l10n = context.l10n;
    final form = _form;
    final counted = form.step == BoardInstallStep.writing || form.step == BoardInstallStep.backingUp;
    return [
      if (form.step case final step? when form.failure == null)
        Text(
          boardInstallStepText(l10n, step, form.percent, waits: waits, followed: form.followed, action: widget.action),
          key: const ValueKey('board-install-step'),
        ),
      if (form.busy) ...[
        const FormGap.small(),
        LinearProgressIndicator(value: counted ? form.percent / 100 : null),
      ],
      if (form.failure case final failure?)
        Text(
          boardInstallFailureText(l10n, failure, waits: waits, action: widget.action),
          key: const ValueKey('board-install-failure'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ];
  }
}

/// The board's screen languages, each by its own name.
Map<String, String> _languages(AppLocalizations l10n) => {
  'en': l10n.languageNameEN,
  'de': l10n.languageNameDE,
  'fr': l10n.languageNameFR,
  'es': l10n.languageNameES,
  'it': l10n.languageNameIT,
};

/// What the task is called, and its start button.
String _actionLabel(AppLocalizations l10n, BoardAction action) => switch (action) {
  BoardAction.update => l10n.boardSetupUpdate,
  BoardAction.repair => l10n.boardSetupRepair,
  BoardAction.restore => l10n.suppliersRestore,
  BoardAction.install || BoardAction.configure => l10n.boardInstallOpen,
};
