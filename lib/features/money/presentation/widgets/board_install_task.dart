// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- Settings › Devices: a board on this computer's cable installed from the app, without a script. The person
// picks the package files (install.json and its images) and the board model, says what the board is for, the language
// of its screen and up to three Wi-Fi networks; the server and its public key are those of the installation the app is
// signed in to. Each step is shown while it runs, and whatever stops the install is said in words: a package for another
// board, a board that does not answer, a write that does not read back (the board is then not restarted on it).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/data/firmware_package_files.dart';
import '../../../../core/devices/device_code.dart' show BoardProfile;
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/board_install_providers.dart';
import 'board_install_texts.dart';

/// The install task for the board at the port [path].
class BoardInstallTask extends ConsumerStatefulWidget {
  const BoardInstallTask({super.key, required this.path});

  final String path;

  @override
  ConsumerState<BoardInstallTask> createState() => _BoardInstallTaskState();
}

/// How many Wi-Fi networks a board holds.
const _networks = 3;

class _BoardInstallTaskState extends ConsumerState<BoardInstallTask> {
  final _names = [for (var i = 0; i < _networks; i++) TextEditingController()];
  final _passwords = [for (var i = 0; i < _networks; i++) TextEditingController()];
  FirmwarePackageFiles? _package;
  BoardProfile? _model;
  BoardRole _role = BoardRole.auto;
  String? _language;

  /// Why the package, the model or the settings are not taken, each under its field.
  String? _packageError, _modelError, _networkError;

  /// The step running, or the last one reached; null before an install.
  BoardInstallStep? _step;
  int _percent = 0;

  /// Why the last install stopped.
  String? _failure;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [..._names, ..._passwords]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final l10n = context.l10n;
    final picked = await ref.read(boardPackagePickerProvider)();
    if (!mounted || picked.isEmpty) return;
    setState(() {
      try {
        final package = readFirmwarePackageFiles(picked);
        _package = package;
        _packageError = null;
        // the package names its board model: offered, and still the person's to confirm
        _model ??= BoardProfile.values.where((p) => p.key == package.package.profile).firstOrNull; // empty-ok: a model this app does not list is chosen by hand
      } on FirmwarePackageRefused catch (e, st) {
        TraceLogger.instance.log(TraceLevel.info, 'devices', 'a picked firmware package refused', error: e, stackTrace: st);
        _package = null;
        _packageError = firmwarePackageRefusalText(l10n, e);
      }
    });
  }

  /// The settings as the form holds them: every network row with a name or a password, in its order.
  BoardSettings _settings(BoardInstallTarget target, String language) => BoardSettings(
    role: _role,
    language: language,
    networks: [
      for (var i = 0; i < _networks; i++)
        if (_names[i].text.isNotEmpty || _passwords[i].text.isNotEmpty) (name: _names[i].text, password: _passwords[i].text),
    ],
    server: target.server,
    publicKey: target.publicKey,
  );

  Future<void> _install(BoardInstallTarget target, BoardInstaller installer, String language) async {
    final l10n = context.l10n;
    final package = _package;
    final model = _model;
    final settings = _settings(target, language);
    final problem = settings.problem;
    setState(() {
      _packageError = package == null ? l10n.boardInstallPackageRequired : _packageError;
      _modelError = model == null ? l10n.boardInstallModelRequired : null;
      _networkError = problem == null ? null : (boardSettingsProblemText(l10n, problem) ?? l10n.boardInstallFailed);
      _failure = null;
    });
    if (package == null || model == null || problem != null) return;
    setState(() {
      _busy = true;
      _step = null;
      _percent = 0;
    });
    try {
      await installer(
        widget.path,
        (package: package.package, files: package.files, boardProfile: model.key, settings: settings),
        step: (s) {
          if (mounted) setState(() => _step = s);
        },
        progress: (written, total) {
          if (mounted) setState(() => _percent = total == 0 ? 100 : written * 100 ~/ total);
        },
      );
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'devices', 'a board install stopped', error: e, stackTrace: st);
      if (mounted) setState(() => _failure = boardInstallFailureText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final target = ref.watch(boardInstallTargetProvider);
    final installer = ref.watch(boardInstallerProvider);
    final appLanguage = Localizations.localeOf(context).languageCode;
    final language = _language ?? (_languages(l10n).containsKey(appLanguage) ? appLanguage : 'en');
    final done = _step == BoardInstallStep.done && _failure == null && !_busy;
    return PopScope(
      // a board half written is not left behind by a stray Back: the install runs to its end or its refusal
      canPop: !_busy,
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
              onPressed: _busy || done || target == null || installer == null
                  ? null
                  : () => _install(target, installer, language),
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
    return [
      OutlinedButton(
        key: const ValueKey('board-install-pick'),
        onPressed: _busy ? null : _pick,
        child: Text(l10n.boardInstallPick),
      ),
      const FormGap.small(),
      Text(
        switch ((_package, _packageError)) {
          (_, final String error) => error,
          (final FirmwarePackageFiles p, null) => l10n.boardInstallPackage(p.package.version, p.package.profile),
          _ => l10n.boardInstallPickHelper,
        },
        key: const ValueKey('board-install-package'),
        style: _packageError == null ? null : TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ];
  }

  /// The board: its model, its use and the language of its screen.
  List<Widget> _boardFields(BuildContext context, String language) {
    final l10n = context.l10n;
    final open = !_busy;
    return [
      AppDropdownField<BoardProfile>(
        key: const ValueKey('board-install-model'),
        label: l10n.boardInstallModel,
        helper: l10n.boardInstallModelHelper,
        error: _modelError,
        value: _model,
        items: [for (final p in BoardProfile.values) (p, p.model)],
        itemKey: (p) => ValueKey('board-install-model-${p.name}'),
        onChanged: open
            ? (p) => setState(() {
                _model = p;
                _modelError = null;
              })
            : null,
      ),
      const FormGap(),
      AppDropdownField<BoardRole>(
        key: const ValueKey('board-install-role'),
        label: l10n.boardInstallRole,
        value: _role,
        items: [for (final r in BoardRole.values) (r, _roleText(l10n, r))],
        onChanged: open ? (r) => setState(() => _role = r ?? _role) : null,
      ),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('board-install-language'),
        label: l10n.boardInstallLanguage,
        value: language,
        items: [for (final MapEntry(:key, :value) in _languages(l10n).entries) (key, value)],
        onChanged: open ? (v) => setState(() => _language = v) : null,
      ),
    ];
  }

  /// The Wi-Fi networks, a name and a password each, in the order the board tries them.
  List<Widget> _networkFields(BuildContext context) {
    final l10n = context.l10n;
    void edited(String _) => setState(() => _networkError = null);
    return [
      Text(l10n.boardInstallNetworks, style: Theme.of(context).textTheme.titleSmall),
      for (var i = 0; i < _networks; i++) ...[
        const FormGap.small(),
        AppTextField(
          key: ValueKey('board-install-network-$i'),
          controller: _names[i],
          label: l10n.boardInstallNetworkName('${i + 1}'),
          error: i == 0 ? _networkError : null,
          enabled: !_busy,
          onChanged: edited,
        ),
        const FormGap.small(),
        AppTextField(
          key: ValueKey('board-install-password-$i'),
          controller: _passwords[i],
          label: l10n.boardInstallNetworkPassword('${i + 1}'),
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          enabled: !_busy,
          onChanged: edited,
        ),
      ],
    ];
  }

  /// Where the install is, or why it stopped.
  List<Widget> _status(BuildContext context) {
    final l10n = context.l10n;
    return [
      if (_step case final step? when _failure == null)
        Text(boardInstallStepText(l10n, step, _percent), key: const ValueKey('board-install-step')),
      if (_busy) ...[
        const FormGap.small(),
        LinearProgressIndicator(value: _step == BoardInstallStep.writing ? _percent / 100 : null),
      ],
      if (_failure case final failure?)
        Text(
          failure,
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
  BoardRole.till => l10n.boardInstallRoleTill,
  BoardRole.roll => l10n.boardInstallRoleRoll,
  BoardRole.tag => l10n.boardInstallRoleTag,
  BoardRole.seat => l10n.boardInstallRoleSeat,
  BoardRole.kiosk => l10n.boardInstallRoleKiosk,
  BoardRole.auto => l10n.boardInstallRoleAuto,
};
