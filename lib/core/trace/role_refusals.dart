// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads when a change of a role's rights is refused, when it is asked for or when a second person agrees.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';
import 'trace_logger.dart';

/// The sentence of [error] when it is about the rights of a role, else null.
String? roleRefusalText(AppLocalizations l10n, Object error) => switch ((serverErrorCode(error), _reasonOf(error))) {
  (DkCode.dkn01, 'rights_not_handed_on') => l10n.refusalRightsNotHandedOn,
  (DkCode.dk409, 'asker_may_no_longer') => l10n.refusalRoleAskerMayNoLonger,
  (DkCode.dk409, 'role_changed') => l10n.refusalRoleChangedSince,
  _ => null,
};

/// The reason the detail of [error] names; null for a refusal of another kind.
String? _reasonOf(Object error) {
  final details = serverErrorDetails(error);
  if (details == null || !details.startsWith('{')) return null;
  try {
    return JsonReader.of(jsonDecode(details), context: 'role_refusal').stringOrNull('reason');
  } on Object catch (e, st) {
    // the generic sentence of the code is shown then
    TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'the detail of a refused role was not read', error: e, stackTrace: st);
    return null;
  }
}
