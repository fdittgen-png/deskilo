// SPDX-License-Identifier: AGPL-3.0-or-later

/// Whether a server takes a new business, as it answers whoever is about to create one (`workspace_creation_open_v1`).
enum CreationRoom {
  /// There is room.
  open,

  /// The server holds as many businesses as it takes.
  full,

  /// Its operator closed it to new businesses.
  closed,

  /// The server does not know the question, did not answer it, or used a word this app does not know.
  unknown;

  /// The server's word [raw].
  static CreationRoom fromWire(Object? raw) => values.firstWhere((room) => room.name == raw, orElse: () => unknown);

  /// Whether nobody can create a business there. Only a clear answer says so: with [unknown] the creation goes on, and the
  /// server still refuses it where there is no room.
  bool get isShut => this == full || this == closed;
}
