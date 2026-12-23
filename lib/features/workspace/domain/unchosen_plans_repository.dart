// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plans nobody chose: people who began with a full share by themselves.

/// One person with a plan nobody chose, and what it costs a month in minor
/// units of the business's currency.
class UnchosenPlan {
  const UnchosenPlan({
    required this.memberId,
    required this.share,
    required this.monthlyMinor,
  });

  final String memberId;

  /// The share in percent.
  final int share;
  final int monthlyMinor;
}

/// The people with a plan nobody chose, as they stood when they were read.
class UnchosenPlans {
  const UnchosenPlans({
    this.people = const [],
    this.monthlyMinor = 0,
    this.revision = '',
  });

  final List<UnchosenPlan> people;

  /// What the plans of all [people] cost a month, in minor units.
  final int monthlyMinor;

  /// Names this list; taking the plans away sends it back.
  final String revision;
}

/// What taking the plans away did: how many people have none now, and how many
/// changes wait for somebody else to decide.
typedef UnchosenPlansCleared = ({int changed, int waiting});

/// Reads the plans nobody chose and takes them away on a person's word.
abstract interface class UnchosenPlansRepository {
  /// The people of [workspaceId] with a plan nobody chose. Needs the right to
  /// manage members.
  Future<UnchosenPlans> fetchUnchosenPlans(String workspaceId);

  /// Takes away the plans of [seen]; refused with DK409 (`DkCode.dk409`) when
  /// the list changed since it was read. Invoiced months stay.
  Future<UnchosenPlansCleared> clearUnchosenPlans(
    String workspaceId,
    UnchosenPlans seen,
  );
}
