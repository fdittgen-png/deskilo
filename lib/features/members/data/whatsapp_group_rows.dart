// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers about the WhatsApp groups, read into their types.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../domain/whatsapp_group.dart';

/// One entry of my_whatsapp_groups_v1.
MyWhatsappGroup myWhatsappGroupOf(Object? raw) {
  final json = JsonReader.of(raw, context: 'my_whatsapp_groups_v1');
  return MyWhatsappGroup(
    id: json.string('id'),
    name: json.string('name'),
    purpose: json.string('purpose'),
    link: json.string('link'),
    linkVersion: json.integer('link_version'),
    openToEverybody: json.isTrue('open_to_everybody'),
    audience: json.objectOrEmpty('for').isEmpty ? null : whatsappAudienceOf(json.objectOrEmpty('for')),
    joined: json.isTrue('joined'),
    broken: json.isTrue('broken'),
  );
}

/// One entry of whatsapp_groups_v1.
ManagedWhatsappGroup managedWhatsappGroupOf(Object? raw) {
  final json = JsonReader.of(raw, context: 'whatsapp_groups_v1');
  return ManagedWhatsappGroup(
    id: json.string('id'),
    name: json.string('name'),
    purpose: json.string('purpose'),
    link: json.string('link'),
    audience: whatsappAudienceOf(json.objectOrEmpty('audience')),
    inUse: json.isTrue('in_use'),
    olderApps: json.isTrue('older_apps'),
    linkVersion: json.integer('link_version'),
    linkOk: json.isTrue('link_ok'),
    reports: json.integer('reports'),
  );
}

/// The answer of conversation_whatsapp_group_v1.
ConversationWhatsapp conversationWhatsappOf(Object? raw) {
  final json = JsonReader.of(raw, context: 'conversation_whatsapp_group_v1');
  WhatsappAudienceChoice named(Object? raw) {
    final group = JsonReader.of(raw, context: 'conversation_whatsapp_group_v1 group');
    return (id: group.string('id'), name: group.string('name'));
  }

  final group = json.objectOrEmpty('group');
  final tied = json.objectOrEmpty('tied');
  return ConversationWhatsapp(
    group: group.isEmpty ? null : named(group),
    mayTie: json.isTrue('may_tie'),
    tied: tied.isEmpty ? null : (id: named(tied).id, name: named(tied).name, inUse: tied['in_use'] == true),
    choices: [for (final choice in json.list('choices')) named(choice)],
  );
}

/// One entry of whatsapp_groups_take_out_v1.
WhatsappLeaver whatsappLeaverOf(Object? raw) {
  final json = JsonReader.of(raw, context: 'whatsapp_groups_take_out_v1');
  final place = json.stringOrNull('place');
  return WhatsappLeaver(
    id: json.string('id'),
    memberId: json.string('member_id'),
    group: json.string('group'),
    place: place == null || place.isEmpty ? null : place,
  );
}
