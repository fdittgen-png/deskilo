// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the payments process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../setup_process.dart';
import '../workspace_feature.dart';

/// The payments levels, lowest first.
const List<SetupLevel> paymentsLevels = [
  SetupLevel('off', features: {}),
  SetupLevel(
    'online',
    features: {WorkspaceFeature.onlinePayments},
    needs: {SetupProcess.money: 'statements'},
  ),
];
