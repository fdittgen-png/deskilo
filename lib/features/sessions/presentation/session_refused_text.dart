// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4800 -- what the studio says when a change of a product, a room or a practitioner was not made: its own reasons in
// their words, and anything else by the server's own refusal (a rule of a room or a practitioner, the sessions switched
// off, no right) before the plain "It could not be saved".
import '../../../core/trace/refusal_text.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_product_commands.dart';
import '../application/session_refused.dart';
import '../application/session_resource_commands.dart';

/// What a refused change of a product says.
String sessionProductRefusalText(
  AppLocalizations l10n,
  SessionRefused<SessionProductRefusal> refused,
) => switch (refused.reason) {
  SessionProductRefusal.itemTaken => l10n.sessionProductItemTaken,
  SessionProductRefusal.moved => l10n.sessionProductMoved,
  SessionProductRefusal.failed => _failed(l10n, refused.error),
};

/// What a refused change of a room or a practitioner says; [nameTaken] is the sentence of a name another one has.
String sessionResourceRefusalText(
  AppLocalizations l10n,
  SessionRefused<SessionResourceProblem> refused, {
  required String nameTaken,
}) => switch (refused.reason) {
  SessionResourceProblem.nameTaken => nameTaken,
  SessionResourceProblem.memberTaken => l10n.sessionPractitionerMemberTaken,
  SessionResourceProblem.accountUnknown => l10n.sessionTeacherAccountUnknown,
  SessionResourceProblem.changed => l10n.sessionResourceChanged,
  SessionResourceProblem.failed => _failed(l10n, refused.error),
};

String _failed(AppLocalizations l10n, Object? error) =>
    (error == null ? null : knownRefusalText(l10n, error)) ??
    l10n.sessionSaveFailed;
