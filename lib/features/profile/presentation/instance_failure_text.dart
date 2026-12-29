// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/instance/instance_bundle.dart';
import '../../../l10n/app_localizations.dart';

/// What a person reads when setting up or checking a server stopped at
/// [error]: a sentence with the way out where the app knows the cause, else
/// the error in its own words.
String instanceFailureText(AppLocalizations l10n, Object error) =>
    error is InstanceBundleUnusable ? l10n.instanceBundleUnusable : '$error';
