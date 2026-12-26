// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a change of the credentials a provider was given.
import '../../../l10n/app_localizations.dart';
import '../domain/event_payload_from_json.dart';
import '../domain/workspace_event.dart';

/// Who set, replaced or cleared which provider's credentials, and the names of the keys (the entry holds no value).
String credentialChangeLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  String actor,
) {
  final area = event.einvoiceCredentials
      ? l10n.eventCredentialAreaEinvoice
      : l10n.eventCredentialAreaPayment;
  final provider = event.credentialProvider;
  final keys = event.credentialKeys.join(', ');
  return switch (event.credentialChange) {
    CredentialChange.clear => l10n.eventCredentialCleared(actor, provider, area, keys),
    CredentialChange.replace => l10n.eventCredentialReplaced(actor, provider, area, keys),
    CredentialChange.set => l10n.eventCredentialSet(actor, provider, area, keys),
  };
}
