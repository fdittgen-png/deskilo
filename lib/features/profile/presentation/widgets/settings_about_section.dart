// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/app_info.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/help/guide_site.dart';
import '../../../../core/links/external_hosts.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/looking_around/look_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/providers/sign_out.dart';

// About-section facts (#560): proper nouns and URLs, identical in every
// UI language — consts like the endonyms, not l10n keys.
const _appName = 'DesKilo';
const _authorName = 'Florian DITTGEN';
const _repoUrl = ExternalHosts.repository;
const _privacyUrl = '${ExternalHosts.repository}/blob/master/PRIVACY.md';
const _paypalName = 'PayPal';
const _paypalHandle = 'paypal.me/FlorianDITTGEN';
const _revolutName = 'Revolut';
const _revolutHandle = 'revolut.me/floriamcep';

  /// #1154 — the About section — version, licence, links, sign-out. One of the four slices of a build() that was 723
  /// lines long; the tiles are unchanged, only the list is cut.
List<Widget> aboutSettingsTiles(
    BuildContext context,
    WidgetRef ref, {
    required AppLocalizations l10n,
    required ColorScheme colorScheme,
  }) =>
      [
          // The guide site, in the app's language. Available to every member.
          ListTile(
            key: const ValueKey('settings-help'),
            leading: const Icon(Icons.help_outline),
            title: Text(l10n.helpTitle),
            onTap: () => openGuide(ref, context),
          ),
          ListTile(
            key: const ValueKey('about-version'),
            leading: const Icon(Icons.info_outline),
            title: const Text(_appName),
            subtitle: switch (ref.watch(appVersionProvider).value) {
              null || '' => null,
              final version => Text(
                l10n.aboutVersion(version),
              ),
            },
          ),
          ListTile(
            key: const ValueKey('about-author'),
            leading: const Icon(Icons.person_outline),
            title: const Text(_authorName),
            subtitle: const Text(ProblemReport.contact),
            onTap: () => ref.read(linkLauncherProvider)(
              Uri(scheme: 'mailto', path: ProblemReport.contact),
            ),
          ),
          ListTile(
            key: const ValueKey('about-source'),
            leading: const Icon(Icons.code),
            title: Text(l10n.aboutOpenSource),
            subtitle: Text(
              l10n.aboutOpenSourceDesc,
            ),
            onTap: () => ref.read(linkLauncherProvider)(Uri.parse(_repoUrl)),
          ),
          // LICENSE-EXCEPTIONS.md §5 — the attribution every copy must
          // keep visible (AGPL §7(b)); legal wording, identical in every
          // language.
          ListTile(
            key: const ValueKey('about-attribution'),
            leading: const Icon(Icons.copyright),
            title: Text(l10n.aboutAttribution),
            subtitle: Text(l10n.aboutAttributionNote),
          ),
          ListTile(
            key: const ValueKey('about-privacy'),
            leading: const Icon(Icons.shield_outlined),
            title: Text(l10n.aboutPrivacy),
            onTap: () => ref.read(linkLauncherProvider)(Uri.parse(_privacyUrl)),
          ),
          ListTile(
            key: const ValueKey('about-issues'),
            leading: const Icon(Icons.bug_report_outlined),
            title: Text(
              l10n.aboutReportBug,
            ),
            onTap: () => ref.read(linkLauncherProvider)(Uri.parse(ProblemReport.issuesUrl)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Column(
              children: [
                Text(
                  l10n.aboutSupportTitle,
                  style: Theme.of(context).textTheme.sectionTitle,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.aboutSupportBody,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          ListTile(
            key: const ValueKey('about-paypal'),
            leading: const Icon(Icons.payment_outlined),
            title: const Text(_paypalName),
            subtitle: const Text(_paypalHandle),
            onTap: () => ref.read(linkLauncherProvider)(
              Uri.parse('https://$_paypalHandle'),
            ),
          ),
          ListTile(
            key: const ValueKey('about-revolut'),
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text(_revolutName),
            subtitle: const Text(_revolutHandle),
            onTap: () => ref.read(linkLauncherProvider)(
              Uri.parse('https://$_revolutHandle'),
            ),
          ),
          // Sign out sits apart from the sections, with the destructive
          // foreground treatment used elsewhere (colorScheme.error, as in
          // the billing validation message).
          if (!ref.watch(lookingAroundProvider)) const Divider(),
          if (!ref.watch(lookingAroundProvider)) ListTile(
            key: const ValueKey('settings-about-section-auth-sign-out'),
            leading: Icon(Icons.logout, color: colorScheme.error),
            title: Text(
              l10n.authSignOut,
              style: TextStyle(color: colorScheme.error),
            ),
            onTap: () async {
              await signOutAndForget(ref);
              // The router's auth redirect takes over from here.
            },
          ),
      ];
