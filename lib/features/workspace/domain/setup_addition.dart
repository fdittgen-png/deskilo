// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3704 (configuration C3, ADR 0054 §5) -- an addition: an independent capability beside the levels of its process.
// A level is a true progression inside a process; an addition is switched on or off on its own, once its process has
// reached the level it needs. The first release has exactly six (setupAdditions); each takes its features out of the
// level that bundled them (`measured`, money `invoices`, purchases `full`). Catalogue version 2 is the one with
// additions; a journey, a file or a template of version 1 (or none) reads its levels with their earlier meaning
// (_setupLegacyAdditions), and its explicit feature choices still win.
import 'levels/setup_level_table.dart';
import 'setup_level.dart';
import 'setup_process.dart';
import 'workspace_feature.dart';

/// One addition of a process: what the setup assistant switches whole beside the levels, in the app and, through
/// `setup_level_catalogue()`, on the server.
class SetupAddition {
  const SetupAddition(
    this.id, {
    required this.process,
    required this.features,
    required this.needs,
    this.orFeature,
  });

  /// Stable id (`door_tablet`, `payment_reminders`, ...); the same id a journey, a file and a template store.
  final String id;
  final SetupProcess process;

  /// What it switches on.
  final Set<WorkspaceFeature> features;

  /// The level of [process] it needs at least.
  final String needs;

  /// A feature that stands in for [needs] while it is on after the change: the door tablet checks people in to places
  /// or to sessions, so a business with sessions on is offered it without booking places. Null: [needs] alone decides.
  final WorkspaceFeature? orFeature;
}

/// #3704 -- the catalogue version with additions. A source without one, or with 1, is read with the earlier meaning.
const setupAdditionsCatalogueVersion = 2;

/// The six additions, in the order the guide names them.
final List<SetupAddition> setupAdditions = [
  const SetupAddition(
    'door_tablet',
    process: SetupProcess.bookings,
    needs: 'simple',
    orFeature: WorkspaceFeature.sessions,
    features: {
      WorkspaceFeature.kioskMode,
      WorkspaceFeature.kioskMemberPhotos,
      WorkspaceFeature.kioskEnrolment,
      WorkspaceFeature.qrBadges,
      WorkspaceFeature.nfcBadges,
      WorkspaceFeature.badgeSignIn,
    },
  ),
  const SetupAddition(
    'payment_reminders',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.paymentReminders,
      WorkspaceFeature.dunning,
      WorkspaceFeature.reminderEmail,
    },
  ),
  const SetupAddition(
    'carnets',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {WorkspaceFeature.carnets},
  ),
  const SetupAddition(
    'guest_passes',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {WorkspaceFeature.guestPasses},
  ),
  const SetupAddition(
    'report_design',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.reportDesignExchange,
      WorkspaceFeature.reportTexts,
      WorkspaceFeature.reportLayouts,
      WorkspaceFeature.reportDesigner,
      // the manifest makes the letter standard a child of the layouts: it goes with them
      WorkspaceFeature.letterStandard,
    },
  ),
  SetupAddition(
    'stock',
    process: SetupProcess.purchases,
    needs: 'expenses',
    features: _stockAdditionFeatures(),
  ),
];

/// The stock addition: `stockManagement` and every feature whose parent chain reaches it, read from the manifest (a
/// stock child joins by its own manifest entry, never by a list here).
Set<WorkspaceFeature> _stockAdditionFeatures() {
  bool reaches(WorkspaceFeature f) {
    for (WorkspaceFeature? p = f; p != null; p = featureManifest[p]?.requires) {
      if (p == WorkspaceFeature.stockManagement) return true;
    }
    return false;
  }

  return {
    for (final f in WorkspaceFeature.values)
      if (reaches(f)) f,
  };
}

/// The addition named [id]; null for one this app does not know (it stays visible as unsupported, never read as off).
SetupAddition? setupAdditionOf(String id) {
  for (final a in setupAdditions) {
    if (a.id == id) return a;
  }
  return null;
}

/// #3704 -- the earlier meaning of a level (catalogue version 1, or a source without a version): the additions it
/// carried. Only choices the source does not state are filled from it; an explicit feature choice wins.
const Map<SetupProcess, Map<String, Set<String>>> _setupLegacyAdditions = {
  SetupProcess.bookings: {
    'measured': {'door_tablet'},
  },
  SetupProcess.money: {
    'invoices': {
      'payment_reminders',
      'carnets',
      'guest_passes',
      'report_design',
    },
  },
  SetupProcess.purchases: {
    'full': {'stock'},
  },
};

/// #3704 -- the additions [vector]'s levels carried in their earlier meaning: a process at or above a level of
/// [_setupLegacyAdditions] carried its additions. A preset keeps them, so its effective features stay as they were.
Set<String> setupLegacyAdditionsOf(SetupLevelVector vector) {
  int rank(SetupProcess p, String? level) =>
      setupLevels[p]!.indexWhere((l) => l.id == level);
  return {
    for (final MapEntry(key: process, value: byLevel)
        in _setupLegacyAdditions.entries)
      for (final MapEntry(key: level, value: additions) in byLevel.entries)
        if (vector[process] != null &&
            rank(process, vector[process]) >= rank(process, level))
          ...additions,
  };
}

/// #3704 -- the features [level] of [process] switched on in its earlier meaning: its own and those of the additions it
/// carried. The server's catalogue keeps this meaning for the readers that do not know additions yet.
Set<WorkspaceFeature> setupLegacyLevelFeatures(
  SetupProcess process,
  SetupLevel level,
) => {
  ...level.features,
  for (final id in _setupLegacyAdditions[process]?[level.id] ?? const <String>{})
    ...?setupAdditionOf(id)?.features,
};
