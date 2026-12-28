// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../auth/providers/sign_out.dart';
import '../../../../directory/presentation/account_portal_entry.dart';
import '../../widgets/application_requests_entry.dart';

/// What stands at the top of the creation and of joining: the person's requests, their account, and signing out, which
/// waits while something is sent ([busy]).
List<Widget> onboardingActions(WidgetRef ref, AppLocalizations l10n, {required bool busy}) => [
  const ApplicationRequestsEntry(),
  const AccountPortalEntry(),
  IconButton(
    key: const ValueKey('onboarding-auth-sign-out'),
    icon: const Icon(Icons.logout),
    tooltip: l10n.authSignOut,
    onPressed: busy ? null : () async => signOutAndForget(ref),
  ),
];
