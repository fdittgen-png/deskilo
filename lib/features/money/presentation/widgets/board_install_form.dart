// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what the install task holds and does: the package picked, the board model, its use, the language of its
// screen and its Wi-Fi networks, and where an install is or why it stopped. The task only shows it; every reason is kept
// typed here and worded where it is shown.
// #5127 -- one form for Install, Update and Repair: an update and a repair take only the package and the model (the
// board keeps its settings). It shows the chip read, asks for the model when the chip is shared, names each wait after
// the restart, and offers to resume a write that stopped on this port or to start it again.
import 'package:flutter/widgets.dart';

import '../../../../core/devices/board_setup.dart';
import '../../../../core/devices/device_code.dart' show BoardNetworkSetup, BoardProfile;
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_install_journal.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/esp_chip_info.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../providers/board_install_providers.dart';

/// How many Wi-Fi networks a board holds.
const boardInstallNetworks = 3;

class BoardInstallForm extends ChangeNotifier {
  BoardInstallForm({required this.path, this.action = BoardAction.install, required this.revision});

  /// The port the board is on.
  final String path;

  /// #5127 -- Install, Update or Repair.
  final BoardAction action;

  /// #5127 -- the revision the settings are written with: the board says it back once ready.
  final int revision;

  /// #5127 -- the chip read from the board, once read.
  EspChipInfo? chip;

  /// #5127 -- the write of this action that stopped on this port before the board was ready; null when none.
  BoardInstallRecord? unfinished;

  final names = [for (var i = 0; i < boardInstallNetworks; i++) TextEditingController()];
  final passwords = [for (var i = 0; i < boardInstallNetworks; i++) TextEditingController()];

  FirmwarePackageFiles? package;
  BoardProfile? model;
  BoardRole role = BoardRole.auto;

  /// The language chosen for the board's screen; null keeps the app's.
  String? language;

  /// Why the picked files are not taken.
  FirmwarePackageRefused? packageRefused;

  /// An install was asked without a package, or without a model.
  bool packageMissing = false, modelMissing = false;

  /// Why the networks (or the installation's address and key) are not written.
  BoardSettingsProblem? settingsProblem;

  /// The step running, or the last one reached; null before an install.
  BoardInstallStep? step;
  int percent = 0;

  /// Why the last install stopped.
  Object? failure;
  bool busy = false;

  /// Installed: the board restarts on what was written.
  bool get done => step == BoardInstallStep.done && failure == null && !busy;

  /// #5257 -- the package divides the board's memory anew: only an install writes it.
  bool get installInstead => switch (failure) {
    BoardWriteRefused(problem: BoardWriteProblem.layoutChanged) => !busy,
    _ => false,
  };

  /// #5127 -- whether the board is followed after its restart (it says ready over its cable): one on the USB link.
  bool get followed => model?.networkSetup == BoardNetworkSetup.usbHost;

  /// #5127 -- reads the write that stopped on this port, for this action.
  Future<void> look(BoardInstaller installer) async {
    final left = await installer.unfinished(path);
    unfinished = left?.action == action ? left : null;
    notifyListeners();
  }

  /// #5127 -- gives up the write that stopped: the next one starts from its beginning (its backup is deleted).
  Future<void> startAgain(BoardInstaller installer) async {
    await installer.drop(path);
    unfinished = null;
    notifyListeners();
  }

  void chooseModel(BoardProfile? value) {
    model = value;
    modelMissing = false;
    notifyListeners();
  }

  void chooseRole(BoardRole? value) {
    role = value ?? role;
    notifyListeners();
  }

  void chooseLanguage(String? value) {
    language = value;
    notifyListeners();
  }

  /// A network was edited: its problem is gone until the next install.
  void networkEdited() {
    if (settingsProblem == null) return;
    settingsProblem = null;
    notifyListeners();
  }

  /// Reads the package [read] gives (null: nothing picked); the board model it names is offered when none is chosen.
  Future<void> pick(Future<FirmwarePackageFiles?> Function() read) async {
    try {
      final picked = await read();
      if (picked == null) return;
      package = picked;
      packageRefused = null;
      packageMissing = false;
      // the package names its board model: offered, and still the person's to confirm
      model ??= BoardProfile.values.where((p) => p.key == picked.package.profile).firstOrNull; // empty-ok: a model this app does not list is chosen by hand
    } on FirmwarePackageRefused catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'devices', 'a picked firmware package refused', error: e, stackTrace: st);
      package = null;
      packageRefused = e;
    }
    notifyListeners();
  }

  BoardSettings _settings(BoardInstallTarget target, String language) => BoardSettings(
    role: role,
    language: language,
    networks: [
      for (var i = 0; i < boardInstallNetworks; i++)
        if (names[i].text.isNotEmpty || passwords[i].text.isNotEmpty) (name: names[i].text, password: passwords[i].text),
    ],
    server: target.server,
    publicKey: target.publicKey,
    needsNetwork: model?.networkSetup != BoardNetworkSetup.usbHost,
    revision: revision,
  );

  /// Writes the board with [installer], once the package, the model and (for an install) the settings hold; otherwise
  /// says which does not and writes nothing. [knownVersion] is what the board said it runs; [ask] asks the
  /// person which model a shared chip is and whether what the board holds may go, and the server what it owes.
  Future<void> install(
    BoardInstallTarget? target,
    BoardInstaller installer,
    String language, {
    String? knownVersion,
    required BoardWriteQuestions ask,
  }) async {
    final package = this.package, model = this.model;
    final settings = action == BoardAction.install && target != null ? _settings(target, language) : null;
    packageMissing = package == null && packageRefused == null;
    modelMissing = model == null;
    settingsProblem = settings?.problem;
    failure = null;
    if (package == null || model == null || settingsProblem != null) return notifyListeners();
    await _run(
      installer,
      (events) => installer.run(
        path,
        (
          action: action,
          package: package.package,
          files: package.files,
          boardProfile: model.key,
          settings: settings,
          knownVersion: knownVersion,
        ),
        events,
      ),
      ask,
    );
  }

  /// #5257 -- puts back what the board held before the write of [kept].
  Future<void> restore(BoardInstaller installer, BoardInstallRecord kept, BoardWriteQuestions ask) =>
      _run(installer, (events) => installer.restore(path, kept, events), ask);

  /// Runs [action] on the board and follows it to its end, or to why it stopped.
  Future<void> _run(
    BoardInstaller installer,
    Future<void> Function(BoardSetupEvents events) action,
    BoardWriteQuestions ask,
  ) async {
    busy = true;
    failure = null;
    step = null;
    percent = 0;
    notifyListeners();
    try {
      await action(
        BoardSetupEvents(
          step: (s) {
            step = s;
            percent = 0;
            notifyListeners();
          },
          progress: (done, total) {
            percent = total == 0 ? 100 : done * 100 ~/ total;
            notifyListeners();
          },
          chip: (c) {
            chip = c;
            notifyListeners();
          },
          ask: ask,
        ),
      );
      unfinished = null;
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'devices', 'a board write stopped', error: e, stackTrace: st);
      failure = e;
      unfinished = await installer.unfinished(path);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final c in [...names, ...passwords]) {
      c.dispose();
    }
    super.dispose();
  }
}
