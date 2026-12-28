// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups of a business: what a person is given of those meant for them, what those who manage them see, and where both are
// read and written. WhatsApp keeps the groups; DesKilo keeps the invitation and for whom it is.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/foundation.dart' show immutable;

/// Whom a group can be for.
enum WhatsappAudienceKind {
  everybody('everybody'),
  roles('roles'),
  activity('activity'),
  classOf('class'),
  course('course'),
  site('site');

  const WhatsappAudienceKind(this.dbValue);

  /// The word the server uses.
  final String dbValue;

  /// The kind [value] names; one this app does not know is refused, never taken for everybody.
  static WhatsappAudienceKind fromDb(String value) => values.firstWhere(
    (kind) => kind.dbValue == value,
    orElse: () => throw FormatException('unknown WhatsApp audience', value),
  );
}

/// For whom a group is: everybody, the holders of [roles], or the people of the one thing [id] names.
@immutable
class WhatsappAudience {
  const WhatsappAudience(this.kind, {this.id, this.roles = const []});

  /// Reads what the server says; [id] is absent once the class, course, activity or site was deleted.
  factory WhatsappAudience.fromJson(Object? raw) {
    final json = JsonReader.of(raw, context: 'whatsapp audience');
    return WhatsappAudience(
      WhatsappAudienceKind.fromDb(json.string('kind')),
      id: json.json['id'] as String?,
      roles: json.json['roles'] == null ? const [] : json.strings('roles'),
    );
  }

  /// Everybody with an active membership.
  static const everybody = WhatsappAudience(WhatsappAudienceKind.everybody);

  final WhatsappAudienceKind kind;

  /// The activity, class, course or site.
  final String? id;

  /// owner, co_owner, admin and member, and the ids of the business's own roles.
  final List<String> roles;

  /// The value as a save sends it.
  Map<String, Object?> toJson() => {
    'kind': kind.dbValue,
    if (kind == WhatsappAudienceKind.roles) 'roles': roles,
    if (kind != WhatsappAudienceKind.roles && kind != WhatsappAudienceKind.everybody) 'id': id,
  };
}

/// One group meant for the person, with what they said of it themselves.
@immutable
class MyWhatsappGroup {
  const MyWhatsappGroup({
    required this.id,
    required this.name,
    required this.purpose,
    required this.link,
    required this.linkVersion,
    required this.openToEverybody,
    this.joined = false,
    this.broken = false,
  });

  /// Reads one entry of my_whatsapp_groups_v1.
  factory MyWhatsappGroup.fromJson(Object? raw) {
    final json = JsonReader.of(raw, context: 'my_whatsapp_groups_v1');
    return MyWhatsappGroup(
      id: json.string('id'),
      name: json.string('name'),
      purpose: json.string('purpose'),
      link: json.string('link'),
      linkVersion: json.integer('link_version'),
      openToEverybody: json.json['open_to_everybody'] == true,
      joined: json.json['joined'] == true,
      broken: json.json['broken'] == true,
    );
  }

  final String id;
  final String name;
  final String purpose;
  final String link;

  /// Which of the group's links [link] is: a report that it does not work names it.
  final int linkVersion;

  /// Whether the raw link may stand on a wall; one of a restricted group may not.
  final bool openToEverybody;

  /// The person said that they are in the group.
  final bool joined;

  /// The person said that this link does not work.
  final bool broken;
}

/// One group as those who manage the groups see it.
@immutable
class ManagedWhatsappGroup {
  const ManagedWhatsappGroup({
    required this.id,
    required this.name,
    required this.link,
    this.purpose = '',
    this.audience = WhatsappAudience.everybody,
    this.inUse = true,
    this.olderApps = false,
    this.linkVersion = 1,
    this.linkOk = true,
    this.reports = 0,
  });

  /// Reads one entry of whatsapp_groups_v1.
  factory ManagedWhatsappGroup.fromJson(Object? raw) {
    final json = JsonReader.of(raw, context: 'whatsapp_groups_v1');
    return ManagedWhatsappGroup(
      id: json.string('id'),
      name: json.string('name'),
      purpose: json.string('purpose'),
      link: json.string('link'),
      audience: WhatsappAudience.fromJson(json.json['audience']),
      inUse: json.json['in_use'] == true,
      olderApps: json.json['older_apps'] == true,
      linkVersion: json.integer('link_version'),
      linkOk: json.json['link_ok'] == true,
      reports: json.integer('reports'),
    );
  }

  final String id;
  final String name;
  final String purpose;
  final String link;
  final WhatsappAudience audience;
  final bool inUse;

  /// The one group older apps show, while it is in use and for everybody.
  final bool olderApps;
  final int linkVersion;

  /// Whether [link] is a whole invitation; one kept from before that was asked may not be.
  final bool linkOk;

  /// How many people say that [link] does not work.
  final int reports;
}

/// What a save of a group answers: its id, and whether a group everybody could read became one for some. The link of such a group is best
/// reset in WhatsApp, because copies of it are about.
typedef WhatsappGroupSaved = ({String id, bool becameRestricted});

/// Where the WhatsApp groups are read and written.
abstract interface class WhatsappGroupRepository {
  /// The groups in use that are meant for the caller now.
  Future<List<MyWhatsappGroup>> mine(String workspaceId);

  /// The present link of one group, checked again at this moment; refused when it is not meant for the caller.
  Future<String> open(String workspaceId, String groupId);

  /// Says or takes back that the caller is in the group.
  Future<void> markJoined(String workspaceId, String groupId, {required bool joined});

  /// Says or takes back that the link [linkVersion] does not work; false when the group has another link by now and nothing was counted.
  Future<bool> markBroken(String workspaceId, String groupId, {required bool broken, required int linkVersion});

  /// All groups, for those who manage them.
  Future<List<ManagedWhatsappGroup>> all(String workspaceId);

  /// Saves the changed values of a group ([changes]), each of which was [seen] so; without [groupId] it makes a new one.
  Future<WhatsappGroupSaved> save(
    String workspaceId, {
    required String? groupId,
    required String requestId,
    required Map<String, Object?> seen,
    required Map<String, Object?> changes,
  });

  /// Puts all groups in the order of [groupIds].
  Future<void> order(String workspaceId, List<String> groupIds);

  /// Chooses the group older apps show; none with null.
  Future<void> chooseForOlderApps(String workspaceId, String? groupId);

  /// Deletes a group with what people said of it.
  Future<void> delete(String workspaceId, String groupId);
}
