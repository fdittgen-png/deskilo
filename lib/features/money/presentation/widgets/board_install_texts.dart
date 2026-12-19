// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what installing a board says: each step, and each reason an install stops, in the person's words.
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_settings.dart';
import '../../../../core/devices/esp_rom/esp_rom_loader.dart';
import '../../../../core/devices/esp_rom/firmware_package.dart';
import '../../../../core/devices/usb_serial_refusal.dart';
import '../../../../core/i18n/rate_format.dart';
import '../../../../l10n/app_localizations.dart';

/// Where an install is; [percent] is how much is written, as the person's language writes a percentage.
String boardInstallStepText(AppLocalizations l10n, BoardInstallStep step, int percent) => switch (step) {
  BoardInstallStep.connecting => l10n.boardInstallStepConnecting,
  BoardInstallStep.checking => l10n.boardInstallStepChecking,
  BoardInstallStep.writing => l10n.boardInstallStepWriting(ratePercentText(percent, locale: l10n.localeName)),
  BoardInstallStep.restarting => l10n.boardInstallStepRestarting,
  BoardInstallStep.done => l10n.boardInstallStepDone,
};

/// Why a package is not installed.
String firmwarePackageRefusalText(AppLocalizations l10n, FirmwarePackageRefused refused) => switch (refused.problem) {
  FirmwarePackageProblem.unreadable => l10n.boardInstallRefusedUnreadable,
  FirmwarePackageProblem.otherBoard => l10n.boardInstallRefusedOtherBoard,
  FirmwarePackageProblem.otherChip => l10n.boardInstallRefusedOtherChip,
  FirmwarePackageProblem.imageChanged => l10n.boardInstallRefusedImageChanged,
  FirmwarePackageProblem.imageMissing => l10n.boardInstallRefusedImageMissing(refused.detail),
  FirmwarePackageProblem.duplicateName => l10n.boardInstallRefusedDuplicateName(refused.detail),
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

/// Why an install stopped once it began.
String boardInstallFailureText(AppLocalizations l10n, Object error) => switch (error) {
  FirmwarePackageRefused() => firmwarePackageRefusalText(l10n, error),
  BoardInstallOverlap() => l10n.boardInstallOverlap,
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
