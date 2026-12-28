// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers about the WhatsApp groups, read into their types.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../domain/whatsapp_group.dart';

/// For whom a group is; the id is absent once the class, course, activity or site was deleted.
WhatsappAudience whatsappAudienceOf(Object? raw) {
  final json = JsonReader.of(raw, context: 'whatsapp audience');
  return WhatsappAudience(
    WhatsappAudienceKind.fromDb(json.string('kind')),
    id: json.stringOrNull('id'),
    roles: [for (final role in json.list('roles')) '$role'],
  );
}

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
