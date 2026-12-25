// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/src/report_strings.dart';
import 'package:flutter/widgets.dart' show Locale;

/// The words and formats of a document in [locale], at once: a test has every
/// language in memory, the app waits for them with `documentStringsOf`.
ReportStrings documentWords(DocumentLocale locale) =>
    documentStringsIn(lookupAppLocalizations(Locale(locale.language)), locale);
