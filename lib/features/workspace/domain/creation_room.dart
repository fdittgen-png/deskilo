// SPDX-License-Identifier: AGPL-3.0-or-later

/// Whether a server takes a new business, as it answers whoever is about to create one (`workspace_creation_open_v1`).
enum CreationRoom {
  /// There is room.
  open,

  /// The server holds as many businesses as it takes.
  full,

  /// Its operator closed it to new businesses.
  closed;

  /// The server's word [raw]. One this app does not know counts as open: the server still refuses the creation itself.
  static CreationRoom fromWire(Object? raw) =>
      values.firstWhere((room) => room.name == raw, orElse: () => open);
}
