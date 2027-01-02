// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1829 — who answers for this installation. The database is shared by
// every workspace on it, so its owner (the platform owner of 0166) and the
// delegates the owner names are shown to everyone signed in. Only the
// owner sees the account ids needed to withdraw a delegation; the server
// decides that, this only reads what it sent.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/instance/instance_jobs.dart';
import 'business_rest.dart';
import 'instance_capacity.dart';
import 'instance_trace_report.dart';
import 'instance_trace_timings.dart';
import 'linked_servers.dart';
import 'operator_old_records.dart';
import 'shown_business.dart';
import 'workspace_clock.dart' show StuckBusiness;

export '../../../core/instance/instance_jobs.dart';
export 'business_rest.dart';
export 'instance_capacity.dart';
export 'linked_servers.dart';
export 'operator_old_records.dart';
export 'shown_business.dart';
export 'workspace_clock.dart' show StuckBusiness;

/// What the signed-in person is for the installation.
enum InstanceRole { owner, delegate }

/// One person answerable for the installation.
class InstanceResponsible {
  const InstanceResponsible({
    required this.name,
    required this.email,
    this.userId,
    this.since,
  });

  final String name;
  final String email;

  /// Present only when the owner is looking: what a withdrawal names.
  final String? userId;
  final DateTime? since;

  static InstanceResponsible? tryParse(Object? json) {
    if (json is! Map) return null;
    final email = '${json['email'] ?? ''}'.trim();
    if (email.isEmpty) return null;
    final name = '${json['name'] ?? ''}'.trim();
    final id = json['user_id'];
    return InstanceResponsible(
      name: name.isEmpty ? email : name,
      email: email,
      userId: id is String && id.isNotEmpty ? id : null,
      since: DateTime.tryParse('${json['since'] ?? ''}'),
    );
  }
}

class InstanceResponsibles {
  const InstanceResponsibles({
    this.installationId = '',
    this.you,
    this.claimable = false,
    this.owners = const [],
    this.delegates = const [],
  });

  final String installationId;

  /// The caller's own role, or null for an ordinary member.
  final InstanceRole? you;

  /// A new instance without an owner, and the caller is its creator.
  final bool claimable;
  final List<InstanceResponsible> owners;
  final List<InstanceResponsible> delegates;

  bool get isOwner => you == InstanceRole.owner;
  bool get isOperator => you != null;

  /// A server older than 0314, or one that could not be read: nobody is
  /// named, and nothing can be changed.
  static const unavailable = InstanceResponsibles();

  /// Unknown or malformed answers fall to [unavailable]; entries without
  /// an e-mail address are dropped rather than shown blank.
  factory InstanceResponsibles.fromJson(Object? json) {
    if (json is! Map) return unavailable;
    // Fail-closed (#2387): a malformed field reads as absent.
    final r = JsonReader.of(json, context: 'instance_responsibles');
    List<InstanceResponsible> people(String key) => [
      for (final x in r.listOrAbsent(key)) ?InstanceResponsible.tryParse(x),
    ];
    return InstanceResponsibles(
      installationId: r.textOrAbsent('installation_id') ?? '',
      you: switch (r.textOrAbsent('you')) {
        'owner' => InstanceRole.owner,
        'delegate' => InstanceRole.delegate,
        _ => null,
      },
      claimable: r.isTrue('claimable'),
      owners: people('owners'),
      delegates: people('delegates'),
    );
  }
}

/// What delegating to an e-mail address came to. The refusals say why, so
/// the screen can too.
enum DelegationOutcome {
  delegated,
  unchanged,
  noAccount,
  unconfirmed,
  alreadyOwner,
  unavailable;

  static DelegationOutcome fromJson(Object? json) {
    if (json is! Map) return unavailable;
    return switch (json['status']) {
      'delegated' => delegated,
      'unchanged' => unchanged,
      'refused' => switch (json['reason']) {
        'no_account' => noAccount,
        'unconfirmed' => unconfirmed,
        'already_owner' => alreadyOwner,
        _ => unavailable,
      },
      _ => unavailable,
    };
  }
}

abstract interface class InstanceRepository {
  Future<InstanceResponsibles> responsibles();
  Future<DelegationOutcome> delegate(String email);

  /// Whether a delegation was actually withdrawn.
  Future<bool> withdraw(String userId);

  /// Whether the caller became the owner of a new instance.
  Future<bool> claim();

  /// #4416 — the newest error reports the apps sent, older than [before]
  /// when given; for the installation's operator only (the server refuses
  /// anyone else). With [number] only the reports a person was shown that
  /// number for. A server without them answers none.
  Future<List<InstanceTraceReport>> traceReports({DateTime? before, String? number});

  /// #4731 — the forms' timings sent since [since]: every form, the slowest first, and the longest tasks; for the
  /// installation's operator only. A server without them answers none.
  Future<TimingOverview> timingOverview({required DateTime since});

  /// #4731 — where the time of the form [route] went since [since]; for the installation's operator only.
  Future<FormBreakdown> formBreakdown(String route, {required DateTime since});

  /// How full the server is, for its operator only; null from a server that does not know it yet.
  Future<InstanceCapacity?> capacity();

  /// Lets the server take [limit] businesses, and new ones only when [takesNew]; the operator needs the second factor.
  /// The figures as they are then.
  Future<InstanceCapacity?> setCapacity({required int limit, required bool takesNew});

  /// What the jobs of the installation did, for its operator only; null from a server that does not say it yet.
  Future<InstallationJobs?> jobs();

  /// The businesses whose chosen date is stuck on a day, for its operator only; null from a server that does not say it yet.
  Future<List<StuckBusiness>?> stuckBusinesses();

  /// The other servers this one names, and its own address; null from a server that has no such list yet.
  Future<LinkedServers?> linkedServers();

  /// Stores [servers] as the whole list; only the operator with the second factor may.
  Future<LinkedServers?> setLinkedServers(List<String> servers);

  /// The businesses at rest, for the operator with the second factor only; null from a server that does not say it yet.
  Future<List<BusinessAtRest>?> businessesAtRest();

  /// The business with the number [business] before it is put to rest; null from a server that does not know this yet.
  Future<BusinessLook?> lookAtBusiness(String business);

  /// Puts the business [id] and its test room to rest: nobody writes to it until it is woken. [note] is for the operator.
  Future<void> restBusiness(String id, {required RestReason reason, required String note});

  /// Wakes the business [id] and its test room.
  Future<void> wakeBusiness(String id);

  /// The businesses that moved away with their old records, for the operator only; null from a server that does not say it yet.
  Future<List<OperatorOldRecords>?> oldRecords();

  /// Asks the owner of the business [id] about its old records from now on, after a no as well. Only the owner answers.
  Future<void> askOldRecords(String id);

  /// The scenarios, the businesses visitors may look at and how many came, for the operator with the second factor only; null
  /// from a server that does not know it yet.
  Future<ShownBusinesses?> shownBusinesses();

  /// Keeps the [file] of a scenario, in place of the one with the same key.
  Future<void> saveLookScenario(Map<String, Object?> file);

  /// Lets visitors look at the business [id] as a part of [scenario].
  Future<void> showBusiness(String id, String scenario);

  /// Takes the business [id] away from the visitors, at once; it stays at rest.
  Future<void> hideBusiness(String id);

  /// A pass with which the tool on the command line acts for the operator for 15 minutes. Needs the second factor.
  Future<String> movePass();
}
