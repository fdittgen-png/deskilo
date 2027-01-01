// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- each board model's flash as its firmware lays it out (firmware/till/partitions.csv, partitions_p4.csv and the
// flash size of its sdkconfig): its chip, the size read back whole before a write, the settings partition, and the parts
// no install, update or repair ever writes: the board's identity and a payment it sent and has not settled (`attempts`)
// and its sales journal (`journal`). An update and a repair also keep its settings. Several models share a chip: the
// person says which one a board is before anything is written.
// #5257 -- and the mode its flash is read in: a chip does not say it, and a board written in another may not start.
import 'device_code.dart' show BoardProfile;
import 'esp_rom/board_settings.dart' show boardSettingsOffset, boardSettingsSize;
import 'esp_rom/esp_rom_loader.dart' show EspChip;

/// A part of a board's flash.
typedef FlashRegion = ({int offset, int size});

class BoardFlash {
  const BoardFlash({
    required this.chip,
    required this.size,
    this.mode = 'dio',
    required this.attempts,
    required this.journal,
  });

  final EspChip chip;

  /// The whole flash, in bytes.
  final int size;

  /// The mode the flash is read in, as esptool names it.
  final String mode;

  /// The identity and the unsettled payment, and the sales journal: never written by the app.
  final FlashRegion attempts, journal;

  /// The settings partition (Wi-Fi, server, use, language).
  FlashRegion get settings => (offset: boardSettingsOffset, size: boardSettingsSize);

  /// What a write keeps: the identity and the unsettled sales always, the settings too when [keepSettings].
  List<FlashRegion> kept({required bool keepSettings}) => [attempts, journal, if (keepSettings) settings];
}

const _mebibyte = 1024 * 1024;

const _classic = BoardFlash(
  chip: EspChip.esp32,
  size: 4 * _mebibyte,
  attempts: (offset: 0x360000, size: 0x6000),
  journal: (offset: 0x366000, size: 0x9a000),
);

const Map<BoardProfile, BoardFlash> _flashes = {
  BoardProfile.e32r40t: _classic,
  BoardProfile.ideaspark: _classic,
  BoardProfile.e32r28t: _classic,
  BoardProfile.crowpanelP4: BoardFlash(
    chip: EspChip.esp32p4,
    size: 16 * _mebibyte,
    attempts: (offset: 0x820000, size: 0x6000),
    journal: (offset: 0x826000, size: 0xba000),
  ),
};

/// [profile]'s flash.
BoardFlash boardFlashOf(BoardProfile profile) => _flashes[profile]!;

/// The board models built on [chip], in the order of the profiles; empty for a chip no model has.
List<BoardProfile> boardsOfChip(EspChip chip) => [
  for (final p in BoardProfile.values)
    if (_flashes[p]?.chip == chip) p,
];

/// Whether [a] and [b] share a byte.
bool flashOverlaps(FlashRegion a, FlashRegion b) => a.offset < b.offset + b.size && b.offset < a.offset + a.size;
