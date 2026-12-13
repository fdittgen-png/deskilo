// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- Settings › Devices: a board on this computer's cable installed from the app, without a script. The person
// picks the package files (install.json and its images) and the board model, says what the board is for, the language
// of its screen and up to three Wi-Fi networks; the server and its public key are those of the installation the app is
// signed in to. Each step is shown while it runs, and whatever stops the install is said in words: a package for another
// board, a board that does not answer, a write that does not read back (the board is then not restarted on it).
// What the task holds and does is its form (BoardInstallForm); this file shows it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/device_code.dart' show BoardProfile;
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/board_install_providers.dart';
import 'board_install_form.dart';
import 'board_install_texts.dart';

/// The install task for the board at the port [path].
class BoardInstallTask extends ConsumerStatefulWidget {
  const BoardInstallTask({super.key, required this.path});

  final String path;

  @override
  ConsumerState<BoardInstallTask> createState() => _BoardInstallTaskState();
}

class _BoardInstallTaskState extends ConsumerState<BoardInstallTask> {
  late final _form = BoardInstallForm(path: widget.path);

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
    return PopScope(
      // a board half written is not left behind by a stray Back: the install runs to its end or its refusal
      canPop: !form.busy,
      child: SheetShell(
        title: l10n.boardInstallOpen,
        children: [
          Row(children: [
            Expanded(child: Text(l10n.boardInstallIntro(widget.path))),
            HelpDot(l10n.boardInstallOpen, anchor: HelpAnchor.settingsDevicesInstall),
          ]),
          const FormGap(),
          ..._packageFields(context),
          const FormGap(),
          ..._boardFields(context, language),
          const FormGap.large(),
          ..._networkFields(context),
          const FormGap(),
          Text(
            target == null ? l10n.boardInstallNoServer : l10n.boardInstallServer(target.server),
            key: const ValueKey('board-install-server'),
          ),
          const FormGap(),
          ..._status(context),
          const FormGap(),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              key: const ValueKey('board-install-start'),
              onPressed: form.busy || form.done || target == null || installer == null
                  ? null
                  : () => form.install(target, installer, language),
              child: Text(l10n.boardInstallStart),
            ),
          ),
        ],
      ),
    );
  }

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

  /// The board: its model, its use and the language of its screen.
  List<Widget> _boardFields(BuildContext context, String language) {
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
      const FormGap(),
      AppDropdownField<BoardRole>(
        key: const ValueKey('board-install-role'),
        label: l10n.boardInstallRole,
        value: form.role,
        items: [for (final r in BoardRole.values) (r, _roleText(l10n, r))],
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
  List<Widget> _status(BuildContext context) {
    final l10n = context.l10n;
    final form = _form;
    return [
      if (form.step case final step? when form.failure == null)
        Text(boardInstallStepText(l10n, step, form.percent), key: const ValueKey('board-install-step')),
      if (form.busy) ...[
        const FormGap.small(),
        LinearProgressIndicator(value: form.step == BoardInstallStep.writing ? form.percent / 100 : null),
      ],
      if (form.failure case final failure?)
        Text(
          boardInstallFailureText(l10n, failure),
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

String _roleText(AppLocalizations l10n, BoardRole role) => switch (role) {
  BoardRole.till => l10n.tillTitle,
  BoardRole.roll => l10n.boardInstallRoleRoll,
  BoardRole.tag => l10n.boardInstallRoleTag,
  BoardRole.seat => l10n.boardInstallRoleSeat,
  BoardRole.kiosk => l10n.memberKioskLabel,
  BoardRole.auto => l10n.boardInstallRoleAuto,
};
