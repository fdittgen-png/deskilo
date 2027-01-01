// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusal to declare a business real while it holds sample data, in words.
import 'package:meta/meta.dart';

import '../../l10n/app_localizations.dart';
import '../data/server_error.dart';

/// What the server says of it, which has no code of its own.
@visibleForTesting
const sampleDataStaysTest =
    'clear the sample data before declaring this space production';

/// The sentence of that refusal; null for any other error.
String? sampleDataRefusalText(AppLocalizations l10n, Object error) =>
    (serverErrorMessage(error) ?? '').contains(sampleDataStaysTest)
    ? l10n.refusalSampleData
    : null;
