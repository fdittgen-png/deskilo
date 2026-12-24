// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';

/// The host's pages, as far as a guide needs them. A page is named the way the
/// guide names it, never by the address of one record.
abstract interface class GuideNavigator {
  /// Speaks when another page is open.
  Listenable get changes;

  /// Whether a control of [page] may be pointed at where the reader is: on
  /// [page], or on the page of a record when [page] is the list of its kind.
  bool shows(String page);

  /// Whether the reader is on [page] just as it was asked for.
  bool isOpen(String page);

  /// Whether [page] shows one record and none of its kind is open.
  bool lacksRecord(String page);

  /// Whether the page on top holds input that nobody has saved.
  bool get holdsInput;

  /// Opens [page], or its list while its record is not known; false when the
  /// reader rather stays. [ask] says that something typed would be lost, so
  /// the reader is asked first; work the host itself knows to be unsaved is
  /// asked about in any case. [atControl] says that the reader sees the
  /// control already: then the page stays, with the dialog open on it.
  Future<bool> open(String page, {required bool ask, required bool atControl});
}
