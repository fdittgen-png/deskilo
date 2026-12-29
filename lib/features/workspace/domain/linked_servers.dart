// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The other servers whose businesses may connect with those of this one, as the server's operator names them. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The list of other servers, and this server's own address.
@immutable
class LinkedServers {
  const LinkedServers({this.ownAddress, this.servers = const []});

  /// The answer of `instance_linked_servers_v1`.
  factory LinkedServers.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'instance_linked_servers_v1');
    return LinkedServers(ownAddress: r.stringOrNull('own_origin'), servers: r.strings('origins'));
  }

  /// The address other servers reach this one at; null while the server does not know it, and then nothing connects.
  final String? ownAddress;

  /// Each as https:// and a name.
  final List<String> servers;
}

/// What a person typed as the address of a server, as the server keeps it: small letters, no space and no last slash.
/// Whether it is an address is the server's to say.
String linkedServerTyped(String text) {
  final said = text.trim().toLowerCase();
  final bare = said.endsWith('/') ? said.substring(0, said.length - 1) : said;
  return bare.contains('://') || bare.isEmpty ? bare : 'https://$bare';
}
