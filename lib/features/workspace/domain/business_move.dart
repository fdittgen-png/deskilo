// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that moves to another server, as its owner sees it: the line of text the new server gave out, and how far the move
// is on this server. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'business_connections.dart';
import 'business_move_people.dart';
import 'business_partners.dart';

/// Why a pasted text is no place on another server.
enum PlaceTextProblem {
  /// Not the line of a new server, or not all of it.
  notAPlace,

  /// The address in it does not begin with https.
  notHttps,
}

/// The place a new server made for one business, read from its line of text.
@immutable
class NewServerPlace {
  const NewServerPlace({
    required this.server,
    required this.address,
    required this.key,
    required this.name,
    required this.country,
    required this.line,
  });

  /// The installation id of the new server.
  final String server;

  /// Where it answers, an https origin.
  final String address;

  /// Its public key.
  final String key;

  /// What it calls itself.
  final String name;

  /// The country it stands in, two capitals.
  final String country;

  /// What the own server gets when the owner agrees: exactly what was read, and nothing the page did not know.
  final Map<String, Object> line;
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
    if (r.stringOrNull('agreed_at') == null) {
      if (r.boolOr('agreed', fallback: true)) throw const FormatException('business_move_v1 did not say whether a move is agreed');
      return none;
    }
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

/// Where a business is that this server has let go, as each of its members reads it.
@immutable
class BusinessMoved {
  const BusinessMoved({
    required this.name,
    required this.address,
    required this.country,
    required this.movedAt,
    this.key = '',
    this.server = '',
    this.business = '',
    this.gone = false,
    this.recordsAskedAt,
    this.recordsGoAt,
  });

  /// The answer of `business_moved_v1`: null when the business has not moved.
  static BusinessMoved? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business_moved_v1');
    if (r.stringOrNull('moved_at') == null) {
      // an answer without a yes or a no is a failed read, never "not moved"
      if (r.boolOr('moved', fallback: true)) throw const FormatException('business_moved_v1 did not say whether the business moved');
      return null;
    }
    return BusinessMoved(
      name: r.string('name'),
      address: r.string('address'),
      country: r.string('country'),
      movedAt: r.dateTime('moved_at'),
      key: r.stringOrNull('key') ?? '',
      server: r.stringOrNull('server') ?? '',
      business: r.stringOrNull('business') ?? '',
      gone: r.boolOr('gone', fallback: false),
      recordsAskedAt: r.dateTimeOrNull('records_asked_at'),
      recordsGoAt: r.dateTimeOrNull('records_go_at'),
    );
  }

  /// The new server: its name, its address and its country.
  final String name;
  final String address;
  final String country;

  /// When this server let the business go.
  final DateTime movedAt;

  /// The public key of the new server, and its installation id: what the app needs to open it. Empty when they are not known.
  final String key;
  final String server;

  /// The name of the business, told once its records go here; empty before.
  final String business;

  /// Whether its old records go or are gone: nobody belongs to it here any more, and no code is given out.
  final bool gone;

  /// When the owner is asked about the old records, told seven days before; and when they go, once the owner agreed.
  final DateTime? recordsAskedAt;
  final DateTime? recordsGoAt;

  /// Whether the app can go there by itself.
  bool get canOpen => key.isNotEmpty && server.isNotEmpty;

  /// The same under another [name], [address] and name of the [business], for a page that is filmed: nobody goes to an invented address.
  BusinessMoved shownAs({required String name, required String address, required String business}) => BusinessMoved(
    name: name,
    address: address,
    country: country,
    movedAt: movedAt,
    business: business,
    gone: gone,
    recordsAskedAt: recordsAskedAt,
    recordsGoAt: recordsGoAt,
  );
}

/// What the owner of a business reads and does about its move, with the second factor, and what each member reads after it.
abstract interface class BusinessMoveRepository {
  /// How far the move of the business of [workspaceId] is. A server from before the move refuses the call as unknown.
  Future<BusinessMove> move(String workspaceId);

  /// Where the business of [workspaceId] is now, for each of its members; null when it has not moved.
  Future<BusinessMoved?> moved(String workspaceId);

  /// The own code of the caller for the business of [workspaceId], on the server that let it go.
  Future<String> code(String workspaceId);

  /// Takes the caller's own member record on this server with the [code] of the old one.
  Future<MoveAnswer> confirm(String code);

  /// Who of the business of [workspaceId] has come, for its owner; null when it did not come from another server.
  Future<MovedPeople?> people(String workspaceId);

  /// Makes a code with which somebody takes the record [memberId] within seven days, without the old server. For the owner; it ends an
  /// older one.
  Future<OwnerCode> ownerCode(String workspaceId, String memberId);

  /// Ends the membership a wrong person took with a code, for the owner, with the [reason] that stands in the history.
  Future<void> endMembership(String workspaceId, String memberId, String reason);

  /// The names of the businesses that ended a membership of the caller in the last thirty days.
  Future<List<String>> endedAccess();

  /// What the business of [workspaceId] connects again after a move, for its owner. A server from before it refuses the call as unknown.
  Future<BusinessConnections> connections(String workspaceId);

  /// The partners on other servers and whether each was told of the move or agreed again, for the owner.
  Future<BusinessPartners> partners(String workspaceId);

  /// Agrees that this business goes to [place].
  Future<void> agree(String workspaceId, NewServerPlace place);
}
