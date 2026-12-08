// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- one level of a process, and a choice of one level per process.
import 'setup_process.dart';
import 'workspace_feature.dart';

/// One level of a process.
class SetupLevel {
  const SetupLevel(this.id, {required this.features, this.needs = const {}});

  /// Stable id within its process (`statements`, `invoices`, …).
  final String id;

  /// What this level adds to the levels below it.
  final Set<WorkspaceFeature> features;

  /// Levels of other processes this one cannot do without, by their
  /// minimum: the tax levels need invoices.
  final Map<SetupProcess, String> needs;
}

/// A choice of one level per process.
typedef SetupLevelVector = Map<SetupProcess, String>;
