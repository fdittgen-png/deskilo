// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a test business goes live, for the person who asks. A business of its own becomes real itself, declared by its
// owner. One of a pair never does: its configuration is taken over by the side that is real already, by whoever may
// deploy there. A test business that ever had a chosen date stays one for good.
import 'workspace.dart';
import 'workspace_permission.dart';

/// The way a test business goes live, or why there is none.
sealed class GoLiveWay {
  const GoLiveWay();
}

/// The business is declared real, as the switch in the settings does.
final class DeclaredReal extends GoLiveWay {
  const DeclaredReal();
}

/// The business is declared real as soon as its sample data is cleared: a real business has none.
final class SampleDataFirst extends GoLiveWay {
  const SampleDataFirst();
}

/// The person goes to [real], the live side of the pair, and takes the configuration over there.
final class TakenOverByRealSide extends GoLiveWay {
  const TakenOverByRealSide(this.real, {required this.toDeployment});

  final Workspace real;

  /// Whether the page to open there is the deployment; else it is the check page of the real side, where the function is
  /// switched on.
  final bool toDeployment;
}

/// This person cannot take the business live, for the reason [why].
final class NotLiveByThisPerson extends GoLiveWay {
  const NotLiveByThisPerson(this.why);

  final NoWayLive why;
}

/// Why a person finds no way to take a test business live.
enum NoWayLive {
  /// It had a chosen date once, so it stays a test business.
  staysTest,

  /// Only its owner or an active co-owner declares it real.
  notItsOwner,

  /// It has a real side the person does not find among their businesses.
  realSideNotOpen,

  /// The person may not deploy to the real side.
  mayNotDeploy,
}

/// What the person has on the real side of a pair; null in each while it is not known, which keeps nobody out: the page
/// there asks again.
typedef RealSideRights = ({
  bool? deploymentsOn,
  bool? guideOn,
  Set<WorkspacePermission>? held,
});

/// The way the test business [business] goes live. [other] is the other side of its pair as far as the person belongs to
/// it, with the [there] they have on it. Two sides that are both tests have no real one: each is declared on its own.
GoLiveWay goLiveWayOf({
  required Workspace business,
  required Workspace? other,
  required RealSideRights there,
  required bool actsAsOwner,
  required bool staysTest,
  required bool sampleData,
}) {
  if (business.pairId.isNotEmpty && other == null) {
    return const NotLiveByThisPerson(NoWayLive.realSideNotOpen);
  }
  if (other != null && !other.isDevelopment) return _overTo(other, there);
  if (staysTest) return const NotLiveByThisPerson(NoWayLive.staysTest);
  if (!actsAsOwner) return const NotLiveByThisPerson(NoWayLive.notItsOwner);
  return sampleData ? const SampleDataFirst() : const DeclaredReal();
}

/// The way over to [real] for somebody with the rights [there].
GoLiveWay _overTo(Workspace real, RealSideRights there) {
  bool may(WorkspacePermission right) => there.held?.contains(right) ?? true;
  if (!may(WorkspacePermission.deployToProd)) {
    return const NotLiveByThisPerson(NoWayLive.mayNotDeploy);
  }
  // The check page is open to whoever configures the business, while its setup guide is on; anybody else is told at the
  // door of the deployment that it is switched off, and who can switch it on.
  final toDeployment =
      (there.deploymentsOn ?? true) ||
      !(there.guideOn ?? true) ||
      !may(WorkspacePermission.manageConfiguration);
  return TakenOverByRealSide(real, toDeployment: toDeployment);
}
