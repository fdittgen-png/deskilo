// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a notice names somebody: never with nothing, so no sentence of the feed
// starts or ends with a gap.
import '../../../core/l10n/customer_name_text.dart';
import '../../../l10n/app_localizations.dart';

/// The name [names] has for the member [id]; for one listed without a name, that the customer has none; for one the
/// names do not hold (left since), that the person is not known. While no names are read at all it is an ellipsis:
/// nobody is said to be unknown before the list has come.
String eventPersonName(AppLocalizations l10n, Map<String, String> names, String? id) {
  // a business always has a member, so an empty map is one that is not read
  if (names.isEmpty) return '…';
  final name = names[id];
  if (name == null) return l10n.eventPersonUnknown;
  return customerNameText(l10n, name);
}
