// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a person was last there, as the server writes it.

/// The last time the person was seen; null when it is hidden or unknown.
DateTime? lastSeenFromJson(Map<String, Object?> db) => switch (db['last_seen_at']) {
  final String at => DateTime.parse(at).toUtc(),
  _ => null,
};

/// Whether the server knows that the person never signed in.
bool neverSeenFromJson(Map<String, Object?> db) => db['never_seen'] == true;
