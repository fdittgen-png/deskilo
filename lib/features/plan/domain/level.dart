// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'level.freezed.dart';

/// A floor of the workspace (spec §3).
@freezed
sealed class Level with _$Level implements SystemStamped {
  const Level._();

  const factory Level({
    required String id,
    required String workspaceId,
    required String name,
    required int sortOrder,

    /// Storage object path of the level's background image (a photo or
    /// blueprint of the real space, 0036), or null when none is set.
    String? backgroundPath,

    /// Whether the whole floor can be reserved as one booking (0050),
    /// like an office's bookable-as-whole.
    @Default(false) bool bookableAsWhole,

    /// Price of a whole-level reservation per half-day, in cents (0050);
    /// 0 = the level books free of supplement.
    @Default(0) int priceCents,

    /// #945 — the site this level stands at; null is the default site.
    String? siteId,
    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _Level;

  /// Whether a background image is set for this level.
  bool get hasBackground => backgroundPath != null;
}

// #4847 -- what a level is called on screen. A level is its id, never its
// name: two levels may share a name ("First floor" at two sites), and each
// surface that lists levels -- Reserve's level menu and chips, the desk
// calendar's groups -- tells them apart the same way. It stands beside
// [Level] so every surface that already reads a level has it, with no
// further import.

/// Level id → the name shown for it, among [levels] (in their order): its
/// own name, or, when another level of [levels] has the same name, that name
/// with its place among them ("First floor (2)").
Map<String, String> levelLabels(Iterable<Level> levels) {
  final counts = <String, int>{};
  for (final level in levels) {
    counts.update(_levelNameKey(level.name), (n) => n + 1, ifAbsent: () => 1);
  }
  final seen = <String, int>{};
  return {
    for (final level in levels)
      level.id: counts[_levelNameKey(level.name)]! < 2
          ? level.name
          : '${level.name} (${seen.update(_levelNameKey(level.name), (n) => n + 1, ifAbsent: () => 1)})',
  };
}

/// Two names a reader takes for the same one are the same name.
String _levelNameKey(String name) => name.trim().toLowerCase();
