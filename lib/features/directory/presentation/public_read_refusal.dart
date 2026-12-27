// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a public page that an installation refuses to answer.
import '../../../core/cache/read_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/discovery_paging.dart';

/// What a public page says when its read was refused; null for every other
/// failure, which keeps its usual words. A public page is read by everybody
/// alike, so the usual advice, to ask an administrator for access, would send
/// the person to somebody who cannot give it.
String? publicReadRefusal(AppLocalizations l10n, Object error) =>
    error is OtherSourcesUnread ||
        classifyReadFailure(error) == ReadFailure.denied
    ? l10n.publicReadRefused
    : null;
