// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One step of the setup guide: what it is about, where it is done, what proves it done, and which businesses have it.
// The steps themselves are the table in `setup_steps.dart`. Pure Dart: the CLI imports it.
import 'known_business_kind.dart';
import 'workspace_feature.dart';

/// The guide's groups, in the order an owner meets them.
enum SetupGroup { open, run, grow, launch }

/// The outcome a step serves (ADR 0047 §4): never "configuration saved".
enum SetupMilestone { bookable, money, invoice, live }

/// Who can act on a step.
enum SetupActor { owner, operator }

/// One step of the guide.
class SetupStep {
  const SetupStep(
    this.id, {
    required this.group,
    required this.milestone,
    required this.route,
    required this.evidence,
    this.feature,
    this.alsoNeeds,
    this.alsoFor,
    this.required = true,
    this.dependsOn = const [],
    this.actor = SetupActor.owner,
    this.estimateMinutes = 5,
    this.holdsSecret = false,
  });

  /// Stable id, shared by the app, the server, the MCP and the help.
  final String id;
  final SetupGroup group;
  final SetupMilestone milestone;

  /// The workspace screen where it is done.
  final String route;

  /// The server detector that proves it (`workspace_setup_status`), or
  /// `manual` for a step the server cannot verify: only those may be
  /// marked done by the owner (ADR 0047 §5).
  final String evidence;

  /// The feature without which the step does not apply; null for always.
  final WorkspaceFeature? feature;

  /// #4223 — a second feature the step needs: it applies only when both are
  /// effective. Null for none. "Prices and plans" prices presence, so it
  /// needs the places as well as billing.
  final WorkspaceFeature? alsoNeeds;

  /// The kind of business that has the step without [alsoNeeds], while the
  /// feature beside it is on: an association charges its members a fee and has
  /// no places. Null for none.
  final ({KnownBusinessKind kind, WorkspaceFeature needs})? alsoFor;

  /// Whether its milestone waits for it.
  final bool required;
  final List<String> dependsOn;
  final SetupActor actor;
  final int estimateMinutes;

  /// Whether the step takes a credential (a payment provider's or the
  /// e-invoicing platform's keys). Such a step is entered in the app by
  /// the person themselves: an assistant never asks for it, and the server
  /// refuses to act on it for one.
  final bool holdsSecret;

  /// Whether the step applies to a business whose main kind has the code [mainKind] (null: it
  /// has not said one) with the features [on].
  bool appliesTo(String? mainKind, Set<WorkspaceFeature> on) {
    if (feature != null && !on.contains(feature)) return false;
    if (alsoNeeds == null || on.contains(alsoNeeds)) return true;
    final also = alsoFor;
    return also != null && also.kind.code == mainKind && on.contains(also.needs);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'group': group.name,
    'milestone': milestone.name,
    'route': route,
    'evidence': evidence,
    'feature': feature?.dbKey,
    if (alsoNeeds != null) 'also_needs': alsoNeeds!.dbKey,
    if (alsoFor case final also?)
      'also_for': {'kind': also.kind.code, 'needs': also.needs.dbKey},
    'required': required,
    'depends_on': dependsOn,
    'actor': actor.name,
    'estimate_minutes': estimateMinutes,
    'secret': holdsSecret,
  };
}
