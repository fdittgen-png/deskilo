// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups of a business: what a person is given of those meant for them, what those who manage them see, and where both are
// read and written. WhatsApp keeps the groups; DesKilo keeps the invitation and for whom it is.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Whom a group can be for.
enum WhatsappAudienceKind {
  everybody('everybody'),
  roles('roles'),
  activity('activity'),
  classOf('class'),
  course('course'),
  site('site'),

  /// For people a newer server names and this app does not.
  unknown('');

  const WhatsappAudienceKind(this.dbValue);

  /// The word the server uses.
  final String dbValue;

  /// The kind [value] names; one this app does not know is [unknown], never everybody.
  static WhatsappAudienceKind fromDb(String value) => values.where((kind) => kind.dbValue == value).firstOrNull ?? unknown;
}

/// For whom a group is: everybody, the holders of [roles], or the people of the one thing [id] names.
class WhatsappAudience {
  const WhatsappAudience(this.kind, {this.id, this.roles = const []});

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

/// For whom a group is; the id is absent once the class, course, activity or site was deleted.
WhatsappAudience whatsappAudienceOf(Object? raw) {
  final json = JsonReader.of(raw, context: 'whatsapp audience');
  return WhatsappAudience(
    WhatsappAudienceKind.fromDb(json.string('kind')),
    id: json.stringOrNull('id'),
    roles: [for (final role in json.list('roles')) '$role'],
  );
}

/// One thing a group can be for, by its id.
typedef WhatsappAudienceChoice = ({String id, String name});

/// What a business has that a group can be for: under each kind what can be chosen. Under the roles only its own ones stand.
typedef WhatsappAudienceChoices = Map<WhatsappAudienceKind, List<WhatsappAudienceChoice>>;

/// One group meant for the person, with what they said of it themselves.
class MyWhatsappGroup {
  const MyWhatsappGroup({
    required this.id,
    required this.name,
    required this.purpose,
    required this.link,
    required this.linkVersion,
    required this.openToEverybody,
    this.audience,
    this.joined = false,
    this.broken = false,
  });

  final String id;
  final String name;
  final String purpose;
  final String link;

  /// The one activity, class, course or site the group is for; null for every other group, and from a server that does not say it.
  final WhatsappAudience? audience;

  /// Which of the group's links [link] is: a report that it does not work names it.
  final int linkVersion;

  /// Whether the raw link may stand on a wall; one of a restricted group may not.
  final bool openToEverybody;

  /// The person said that they are in the group.
  final bool joined;

  /// The person said that this link does not work.
  final bool broken;
}

/// One group as the server gives it at the moment somebody opens it.
typedef OpenedWhatsappGroup = ({String id, String name, String purpose, String link, int linkVersion});

/// One group as those who manage the groups see it.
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

/// The WhatsApp group a group conversation goes on in, as the person may know of it.
class ConversationWhatsapp {
  const ConversationWhatsapp({this.group, this.mayTie = false, this.tied, this.choices = const []});

  /// The group the conversation goes on in, when it is meant for the person now.
  final WhatsappAudienceChoice? group;

  /// Whether the person chooses the group of this conversation.
  final bool mayTie;

  /// The group that is chosen, for whoever may choose; it may be switched off.
  final ({String id, String name, bool inUse})? tied;

  /// The groups in use to choose from.
  final List<WhatsappAudienceChoice> choices;
}

/// Somebody who said that they are in a group which is no longer meant for them.
class WhatsappLeaver {
  const WhatsappLeaver({required this.id, required this.memberId, required this.group, this.place});

  final String id;
  final String memberId;

  /// The name of the group.
  final String group;

  /// The class, course or activity the person has no place in any more; null when they left, lost a role or the group is for others.
  final String? place;
}

/// Where the WhatsApp groups are read and written.
abstract interface class WhatsappGroupRepository {
  /// The groups in use that are meant for the caller now.
  Future<List<MyWhatsappGroup>> mine(String workspaceId);

  /// One group with its present link, checked again at this moment; refused when it is not meant for the caller.
  Future<OpenedWhatsappGroup> open(String workspaceId, String groupId);

  /// Says or takes back that the caller is in the group.
  Future<void> markJoined(String workspaceId, String groupId, {required String requestId, required bool joined});

  /// Says or takes back that the link [linkVersion] does not work; false when the group has another link by now and nothing was counted.
  Future<bool> markBroken(String workspaceId, String groupId, {required String requestId, required bool broken, required int linkVersion});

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
  Future<void> arrange(String workspaceId, List<String> groupIds);

  /// Chooses the group older apps show; none with null.
  Future<void> chooseForOlderApps(String workspaceId, String? groupId);

  /// Deletes a group with what people said of it.
  Future<void> delete(String workspaceId, String groupId);

  /// The group the conversation [conversationId] goes on in.
  Future<ConversationWhatsapp> ofConversation(String conversationId);

  /// Ties the conversation to [groupId], or to none; refused when it is no longer tied to [seen].
  Future<void> tieConversation(String conversationId, {required String? groupId, required String? seen});

  /// The words of those of [messageIds] that may go along to WhatsApp, by their id.
  Future<Map<String, String>> wordsAlong(String conversationId, List<String> messageIds);

  /// Who is to be taken out of a group, for those who manage the groups.
  Future<List<WhatsappLeaver>> toTakeOut(String workspaceId);

  /// Says that the entry [leaverId] is done.
  Future<void> takenOut(String workspaceId, String leaverId);
}
