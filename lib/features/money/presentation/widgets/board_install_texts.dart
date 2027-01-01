// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what installing a board says: each step, and each reason an install stops, in the person's words.
// #5127 -- also the backup, the read-back, each wait after the restart (with its length), the chip read, and the
// reasons an update, a repair or the wait for the board stops.
import '../../../../core/devices/board_readiness.dart';
import '../../../../core/devices/board_ready_waits.dart';
import '../../../../core/devices/esp_rom/board_backup.dart';
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_install_journal.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/esp_chip_info.dart';
import '../../../../core/devices/esp_rom/esp_rom_loader.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/devices/usb_serial_refusal.dart';
import '../../../../core/i18n/rate_format.dart';
import '../../../../l10n/app_localizations.dart';

/// The chips by the names their maker gives them.
const _chipNames = {EspChip.esp32: 'ESP32', EspChip.esp32p4: 'ESP32-P4'};

/// The chip as its maker names it; null for one the app does not know.
String? espChipName(EspChip chip) => _chipNames[chip];

/// The chip read from the board: its name, its revision and its address.
String boardChipText(AppLocalizations l10n, EspChipInfo chip) => switch (espChipName(chip.chip)) {
  final name? => l10n.boardSetupChip(name, '${chip.major}.${chip.minor}', chip.mac),
  null => l10n.boardSetupChipUnknown,
};

/// Where a write is; [percent] is how much of the step is done; [waits] the waits after the restart; [followed]
/// whether the board says ready over its cable (otherwise it is done once restarted).
String boardInstallStepText(
  AppLocalizations l10n,
  BoardInstallStep step,
  int percent, {
  ReadyWaits? waits,
  bool followed = true,
  BoardAction action = BoardAction.install,
}) {
  final shown = ratePercentText(percent, locale: l10n.localeName);
  final w = waits ?? ReadyWaits();
  return switch (step) {
    BoardInstallStep.connecting => l10n.boardInstallStepConnecting,
    BoardInstallStep.checking => l10n.boardInstallStepChecking,
    BoardInstallStep.backingUp => l10n.boardSetupStepBackingUp(shown),
    BoardInstallStep.writing => l10n.boardInstallStepWriting(shown),
    BoardInstallStep.verifying => l10n.boardSetupStepVerifying,
    BoardInstallStep.restarting => l10n.boardInstallStepRestarting,
    BoardInstallStep.waitingHello => l10n.boardSetupStepWaitingHello(w.seconds(ReadyWait.hello)),
    BoardInstallStep.waitingState => l10n.boardSetupStepWaitingState(w.seconds(ReadyWait.state)),
    BoardInstallStep.waitingReady => l10n.boardSetupStepWaitingReady(w.seconds(ReadyWait.ready)),
    BoardInstallStep.done when action == BoardAction.restore => l10n.boardSetupStepDoneRestored,
    BoardInstallStep.done when !followed && action == BoardAction.install => l10n.boardInstallStepDone,
    BoardInstallStep.done when !followed => l10n.boardSetupStepDoneWifi,
    BoardInstallStep.done => l10n.boardSetupStepDoneReady,
  };
}

/// Why a package is not installed.
String firmwarePackageRefusalText(AppLocalizations l10n, FirmwarePackageRefused refused) => switch (refused.problem) {
  FirmwarePackageProblem.unreadable => l10n.boardInstallRefusedUnreadable,
  FirmwarePackageProblem.otherBoard => l10n.boardInstallRefusedOtherBoard,
  FirmwarePackageProblem.otherChip => l10n.boardInstallRefusedOtherChip,
  FirmwarePackageProblem.imageChanged => l10n.boardInstallRefusedImageChanged,
  FirmwarePackageProblem.imageMissing => l10n.boardInstallRefusedImageMissing(refused.detail),
  FirmwarePackageProblem.duplicateName => l10n.boardInstallRefusedDuplicateName(refused.detail),
  FirmwarePackageProblem.badHeader => l10n.boardInstallRefusedBadHeader,
  FirmwarePackageProblem.badPartitionTable => l10n.boardInstallRefusedBadTable,
};

/// Why the settings are not written; null for a problem the form cannot have (it offers three networks and the board's
/// own languages).
String? boardSettingsProblemText(AppLocalizations l10n, BoardSettingsProblem problem) => switch (problem) {
  BoardSettingsProblem.noNetwork => l10n.boardInstallNoNetwork,
  BoardSettingsProblem.networkName => l10n.boardInstallNetworkNameBad,
  BoardSettingsProblem.networkPassword => l10n.boardInstallNetworkPasswordBad,
  BoardSettingsProblem.server => l10n.boardInstallServerBad,
  BoardSettingsProblem.publicKey => l10n.boardInstallKeyBad,
  BoardSettingsProblem.tooManyNetworks || BoardSettingsProblem.language => null,
};

/// Why a write, or the wait for the board after it, stopped once it began; [waits] gives the length of a wait that ran
/// out.
String boardInstallFailureText(
  AppLocalizations l10n,
  Object error, {
  ReadyWaits? waits,
  BoardAction action = BoardAction.install,
}) => switch (error) {
  FirmwarePackageRefused() => firmwarePackageRefusalText(l10n, error),
  BoardInstallOverlap() when action == BoardAction.install => l10n.boardInstallOverlap,
  BoardInstallOverlap() => l10n.boardSetupKeptOverlap,
  BoardWriteRefused() => _boardWriteRefusedText(l10n, error),
  BoardBackupUnreadable() when action == BoardAction.restore => l10n.boardSetupBackupGone,
  BoardBackupUnreadable() => l10n.boardSetupBackupFailed,
  BoardNotReady() => _boardNotReadyText(l10n, error, waits ?? ReadyWaits()),
  EspNoAnswer() => l10n.boardInstallNoAnswer,
  EspRefused() => l10n.boardInstallBoardRefused,
  EspVerifyFailed() => l10n.boardInstallVerifyFailed,
  // #5125 -- the port itself, as the person can act on it
  UsbSerialRefused(problem: UsbSerialProblem.inUse) => l10n.boardInstallPortInUse,
  UsbSerialRefused(problem: UsbSerialProblem.accessDenied) => l10n.boardInstallPortDenied,
  UsbSerialRefused(problem: UsbSerialProblem.driverMissing) => l10n.boardInstallDriverMissing,
  UsbSerialRefused(problem: UsbSerialProblem.gone) => l10n.boardInstallPortGone,
  UsbSerialRefused(problem: UsbSerialProblem.timedOut) => l10n.boardInstallNoAnswer,
  _ => l10n.boardInstallFailed,
};

/// #5127, #5257 -- why a write did not begin.
String _boardWriteRefusedText(AppLocalizations l10n, BoardWriteRefused refused) => switch (refused.problem) {
  BoardWriteProblem.modelNotConfirmed => l10n.boardSetupModelNotConfirmed,
  BoardWriteProblem.versionUnknown => l10n.boardSetupVersionUnknown,
  BoardWriteProblem.notNewer => l10n.boardSetupNotNewer(refused.detail),
  BoardWriteProblem.notSame => l10n.boardSetupNotSame(refused.detail),
  BoardWriteProblem.backupFailed => l10n.boardSetupBackupFailed,
  BoardWriteProblem.flashSize => l10n.boardSetupFlashSize,
  BoardWriteProblem.flashMode => l10n.boardSetupFlashMode,
  BoardWriteProblem.layoutChanged => l10n.boardSetupLayoutChanged,
  BoardWriteProblem.salesKept => l10n.boardSetupSalesKept,
  BoardWriteProblem.eraseNotConfirmed => l10n.boardSetupEraseNotConfirmed,
  BoardWriteProblem.otherBoard => l10n.boardSetupBackupOtherBoard,
  BoardWriteProblem.laterSales => l10n.boardSetupLaterSales,
};

/// #5127 -- why the board written is not taken for ready.
String _boardNotReadyText(AppLocalizations l10n, BoardNotReady e, ReadyWaits waits) => switch (e.problem) {
  BoardNotReadyProblem.otherBoard => l10n.boardSetupOtherBoard(e.said),
  BoardNotReadyProblem.otherRole => l10n.boardSetupOtherRole(switch (BoardRole.values.where((r) => r.name == e.said).firstOrNull) {
    final role? => boardRoleText(l10n, role),
    null => e.said,
  }),
  BoardNotReadyProblem.otherRevision => l10n.boardSetupOtherRevision,
  BoardNotReadyProblem.timedOut => switch (e.wait) {
    ReadyWait.hello => l10n.boardSetupNoHello(waits.seconds(ReadyWait.hello)),
    ReadyWait.state => l10n.boardSetupNoState(waits.seconds(ReadyWait.state)),
    ReadyWait.ready || ReadyWait.backupDays => l10n.boardSetupNoReady(waits.seconds(ReadyWait.ready)),
  },
};

/// What a board is for, in the person's words.
String boardRoleText(AppLocalizations l10n, BoardRole role) => switch (role) {
  BoardRole.till => l10n.tillTitle,
  BoardRole.roll => l10n.boardInstallRoleRoll,
  BoardRole.tag => l10n.boardInstallRoleTag,
  BoardRole.seat => l10n.boardInstallRoleSeat,
  BoardRole.kiosk => l10n.memberKioskLabel,
  BoardRole.auto => l10n.boardInstallRoleAuto,
};
