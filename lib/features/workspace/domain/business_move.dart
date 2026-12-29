// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that moves to another server, as its owner sees it: the line of text the new server gave out, and how far the move
// is on this server. Pure.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/backend/backend_endpoint.dart';

/// Why a pasted text is no place on another server.
enum PlaceTextProblem {
  /// Not the line of a new server, or not all of it.
  notAPlace,

  /// The address in it does not begin with https.
  notHttps,
}

/// A pasted text that is no place on another server.
class PlaceTextRefused implements Exception {
  const PlaceTextRefused(this.problem);

  final PlaceTextProblem problem;

  /// The kind of the problem alone, never the pasted text.
  @override
  String toString() => 'PlaceTextRefused(${problem.name})';
}

/// The place a new server made for one business, read from its line of text.
@immutable
class NewServerPlace {
  const NewServerPlace._(this._fields);

  /// Reads the pasted [text] by the rules of the server; throws [PlaceTextRefused].
  factory NewServerPlace.parse(String text) {
    const refused = PlaceTextRefused(PlaceTextProblem.notAPlace);
    final Object? json;
    try {
      json = jsonDecode(text.trim());
    } on FormatException {
      // trace-exempt: a pasted text is not repeated in a report, the form says what to do
      throw refused;
    }
    if (json is! Map || json['format'] != 1) throw refused;
    final fields = <String, String>{};
    for (final name in _names) {
      final value = json[name];
      if (value is! String) throw refused;
      fields[name] = value;
    }
    final place = NewServerPlace._(fields);
    if (![fields['place'], fields['business'], place.server].every((id) => _id.hasMatch(id!)) ||
        !_print.hasMatch(fields['hand_back']!) ||
        !_country.hasMatch(place.country) ||
        place.name.isEmpty ||
        place.name.length > 200) {
      throw refused;
    }
    if (Uri.tryParse(place.address)?.scheme != 'https') throw const PlaceTextRefused(PlaceTextProblem.notHttps);
    if (canonicalBackendUrl(place.address) != place.address || validateBackendEndpoint(place.address, place.key) != null) {
      throw refused;
    }
    return place;
  }

  static const _names = ['place', 'business', 'server', 'address', 'key', 'name', 'country', 'hand_back'];
  static final _id = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');
  static final _print = RegExp(r'^[0-9a-f]{64}$');
  static final _country = RegExp(r'^[A-Z]{2}$');

  final Map<String, String> _fields;

  /// The installation id of the new server.
  String get server => _fields['server']!;

  /// Where it answers, an https origin.
  String get address => _fields['address']!;

  /// Its public key.
  String get key => _fields['key']!;

  /// What it calls itself.
  String get name => _fields['name']!;

  /// The country it stands in, two capitals.
  String get country => _fields['country']!;

  /// What the own server gets when the owner agrees: exactly what was read, and nothing the page did not know.
  Map<String, Object> toJson() => {'format': 1, ..._fields};
}

/// How far the move of a business is on this server.
@immutable
class BusinessMove {
  const BusinessMove({this.agreedAt, this.name = '', this.address = '', this.country = '', this.releasedAt, this.release});

  /// Nobody agreed to a move.
  static const none = BusinessMove();

  /// The answer of `business_move_v1` and `business_move_agree_v1`.
  factory BusinessMove.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business_move_v1');
    // an answer without a yes or a no is a failed read, never "nothing agreed"
    if (r.json['agreed'] is! bool) throw const FormatException('business_move_v1 did not say whether a move is agreed');
    if (!r.isTrue('agreed')) return none;
    return BusinessMove(
      agreedAt: r.dateTime('agreed_at'),
      name: r.string('name'),
      address: r.string('address'),
      country: r.string('country'),
      releasedAt: r.dateTimeOrNull('released_at'),
      release: r.stringOrNull('release'),
    );
  }

  /// When the owner agreed; null when nobody did.
  final DateTime? agreedAt;

  /// The new server: its name, its address and its country.
  final String name;
  final String address;
  final String country;

  /// When this server let the business go; null before.
  final DateTime? releasedAt;

  /// The code that opens the last copy on the new server. It lives on the page alone.
  final String? release;

  /// The same move under another [name], [address] and [release], for a page that is filmed.
  BusinessMove shownAs({required String name, required String address, required String? release}) => BusinessMove(
    agreedAt: agreedAt,
    name: name,
    address: address,
    country: country,
    releasedAt: releasedAt,
    release: release,
  );

  /// Without the release, so that no log can hold it.
  @override
  String toString() => 'BusinessMove(agreed: ${agreedAt != null}, released: ${releasedAt != null})';
}

/// What the owner of a business reads and does about its move. Both ask for the second factor.
abstract interface class BusinessMoveRepository {
  /// How far the move of the business of [workspaceId] is; null from a server that does not know it yet.
  Future<BusinessMove?> move(String workspaceId);

  /// Agrees that this business goes to [place].
  Future<void> agree(String workspaceId, NewServerPlace place);
}
