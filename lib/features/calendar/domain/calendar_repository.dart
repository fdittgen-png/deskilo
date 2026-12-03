// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/calendar/calendar_item.dart';

/// #4418 -- what an access-log entry read (`data_access_log.category`), where a screen names it in words.
enum DataAccessCategory {
  negotiations,

  /// A read of a managed profile (#914).
  profile,

  /// Any other category (`finances`, `messages`, `export`, or one a newer server keeps): shown as it came.
  unknown;

  static DataAccessCategory of(String? wire) =>
      values.firstWhere((c) => c != unknown && c.name == wire, orElse: () => unknown);
}

/// One entry in the access log (#719): who read what about whom, when.
class DataAccessEntry implements SystemStamped {
  const DataAccessEntry({
    required this.id,
    required this.actorMemberId,
    required this.subjectMemberId,
    required this.category,
    required this.at,
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  final String id;
  final String actorMemberId;
  final String subjectMemberId;

  /// `finances` · `messages` · `export`.
  final String category;
  final DateTime at;

  /// [category] where a screen names it in words.
  DataAccessCategory get kind => DataAccessCategory.of(category);

  factory DataAccessEntry.fromRow(Map<String, dynamic> row) => DataAccessEntry(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        actorMemberId: row['actor_member_id'] as String,
        subjectMemberId: row['subject_member_id'] as String,
        category: row['category'] as String,
        at: DateTime.parse(row['at'] as String).toUtc(),
      );
}

/// Who could look at my data, by category (#719) — member ids for the
/// categories a role grants, and a rule name for the ones every member
/// or only participants hold.
class AccessMap {
  const AccessMap({
    required this.finances,
    required this.membersAdmin,
    this.negotiations = const [],
    this.profile = const [],
  });

  final List<String> finances;
  final List<String> membersAdmin;

  /// #739 — who may read my price negotiations besides me.
  final List<String> negotiations;

  /// #914 — who may administer my profile while it is a MANAGED one.
  /// Empty once it is mine: nobody administers it but me.
  final List<String> profile;

  factory AccessMap.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'calendar_access_map');
    return AccessMap(
      finances: r.strings('finances'),
      membersAdmin: r.strings('members_admin'),
      negotiations: r.strings('negotiations'),
      profile: r.strings('profile'),
    );
  }

  static const empty = AccessMap(finances: [], membersAdmin: []);
}

/// The calendar hub's data (#718) and the GDPR self-service behind it
/// (#719). Every method's AUTHORITY is the server's: the RPCs apply the
/// access rules and write the access log; this is only the wire.
abstract class CalendarRepository {
  Future<CalendarPage> fetchItems(String workspaceId, CalendarQuery query);

  Future<AccessMap> whoCanAccessMe(String workspaceId);

  /// Rows about ME (any member), or the workspace's (manageMembers).
  Future<List<DataAccessEntry>> fetchAccessLog(String workspaceId);

  /// Art. 20 — everything I am the subject of, as one JSON document.
  Future<Map<String, dynamic>> exportMyData(String workspaceId);

  /// Art. 17 — leave the workspace and clear what may be cleared.
  Future<void> eraseMyMembership(String workspaceId);
}
