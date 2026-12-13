// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what the install task holds and does: the package picked, the board model, its use, the language of its
// screen and its Wi-Fi networks, and where an install is or why it stopped. The task only shows it; every reason is kept
// typed here and worded where it is shown.
import 'package:flutter/widgets.dart';

import '../../../../core/devices/device_code.dart' show BoardNetworkSetup, BoardProfile;
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../providers/board_install_providers.dart';

/// How many Wi-Fi networks a board holds.
const boardInstallNetworks = 3;

class BoardInstallForm extends ChangeNotifier {
  BoardInstallForm({required this.path});

  /// The port the board is on.
  final String path;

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
  );

  /// Installs on the board with [installer], once the package, the model and the settings hold; otherwise says which does
  /// not and writes nothing.
  Future<void> install(BoardInstallTarget target, BoardInstaller installer, String language) async {
    final package = this.package, model = this.model;
    final settings = _settings(target, language);
    packageMissing = package == null && packageRefused == null;
    modelMissing = model == null;
    settingsProblem = settings.problem;
    failure = null;
    if (package == null || model == null || settingsProblem != null) return notifyListeners();
    busy = true;
    step = null;
    percent = 0;
    notifyListeners();
    try {
      await installer(
        path,
        (package: package.package, files: package.files, boardProfile: model.key, settings: settings),
        step: (s) {
          step = s;
          notifyListeners();
        },
        progress: (written, total) {
          percent = total == 0 ? 100 : written * 100 ~/ total;
          notifyListeners();
        },
      );
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'devices', 'a board install stopped', error: e, stackTrace: st);
      failure = e;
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
