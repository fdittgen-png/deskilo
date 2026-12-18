// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/entry_intents.dart';
import '../../../../app/route_classes.dart';
import '../../../../core/help/guide_site.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/privacy_policy.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../providers/profile_providers.dart';
import '../widgets/privacy_notice_view.dart';

/// #751 — the GDPR consent. Shown by the router before anything else
/// while the account has not accepted [kPrivacyPolicyVersion]; shown
/// again on demand (review mode) from Settings → Privacy & data, where
/// it only reads. The whole text is on the screen — no "see the policy"
/// link standing in for it — and the button waits for the checkbox.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key, this.review = false});

  final bool review;

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  bool _accepted = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final profileAsync = ref.watch(myProfileProvider);
    final profile = profileAsync.value;
    final acceptedAt = profile?.privacyAcceptedAt;
    final notice = ref.watch(privacyNoticesProvider).value?.installation;
    final requiredVersion = ref.watch(requiredPrivacyVersionProvider);
    // #1650 — a profile that could not be FETCHED is not a profile that
    // never accepted: the form would record a fresh acceptance over an
    // unknown state. The router sends here for both; only this screen
    // can tell them apart, and it answers the failure with a retry.
    final failure = profileAsync.isLoading ? null : profileAsync.error;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.consentTitle,
        leading: PageBackButton.fallback(context),
        impliesBack: widget.review,
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            // #4795 -- the policy's parts are the page's sections, each name beside its text at the desk.
            child: KeyedSubtree(
              key: const ValueKey('consent-text'),
              child: SectionedPage(
              id: 'consent',
              sections: [
                for (final (i, s) in privacySections(l10n).indexed)
                  PageSection(
                    id: 'policy-$i',
                    title: s.title,
                    padded: true,
                    children: [
                      Text(s.body, style: theme.textTheme.bodyMedium),
                      if (s.more.isNotEmpty) ...[
                        const FormGap.small(),
                        Text(s.more, style: theme.textTheme.bodyMedium),
                      ],
                    ],
                  ),
                // #1914 — the notice the server publishes for this
                // installation: the controller and every recipient.
                if (notice != null)
                  PageSection(
                    id: 'notice',
                    title: l10n.privacyNoticeTitle,
                    padded: true,
                    children: [PrivacyNoticeView(notice: notice, showVersion: false)],
                  ),
              ],
              header: [
                Text(
                  l10n.consentIntro,
                  style: theme.textTheme.bodyLarge,
                ),
                const FormGap(),
                Text(
                  l10n.consentVersionNumber(requiredVersion),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (widget.review && acceptedAt != null)
                  Text(
                    l10n.consentAcceptedOn(
                            appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(acceptedAt)),
                            profile?.privacyAcceptedVersion ?? ''),
                    key: const ValueKey('consent-accepted-on'),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(spacing: AppSpacing.sm, children: [
                  // #1914 — the rights and the contact stay reachable
                  // before anything is accepted (/privacy is public).
                  TextButton.icon(
                    key: const ValueKey('consent-rights'),
                    onPressed: () => context.push(Routes.privacy),
                    icon: const Icon(Icons.gavel_outlined, size: 18),
                    label: Text(l10n.privacyNoticeRightsRoute),
                  ),
                  TextButton.icon(
                    key: const ValueKey('consent-help'),
                    onPressed: () => openGuide(ref, context, anchor: 'user.privacy.consent'),
                    icon: const Icon(Icons.help_outline, size: 18),
                    label: Text(l10n.consentReadInHelp),
                  ),
                  TextButton.icon(
                    key: const ValueKey('consent-wiki'),
                    onPressed: () =>
                        ref.read(linkLauncherProvider)(Uri.parse(kPrivacyGuideUrl)),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text(l10n.consentReadOnWiki),
                  ),
                ]),
              ],
              ),
            ),
          ),
          if (failure != null)
            ReadFailureBanner(
              key: const ValueKey('consent-unavailable'),
              error: failure,
              onRetry: () => ref.invalidate(myProfileProvider),
            )
          else if (!widget.review)
            Material(
              elevation: 4,
              color: theme.colorScheme.surface,
              child: Padding(
                padding: AppSpacing.lgAll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CheckboxListTile(
                      key: const ValueKey('consent-checkbox'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(l10n.consentCheckbox),
                      value: _accepted,
                      onChanged: (v) => setState(() => _accepted = v ?? false),
                    ),
                    FilledButton(
                      key: const ValueKey('consent-accept'),
                      onPressed: _accepted ? _accept : null,
                      child: Text(l10n.consentAccept),
                    ),
                  ],
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Future<void> _accept() async {
    final l10n = context.l10n;
    final ok = await runGuarded(
      context,
      domain: 'privacy',
      message: 'accept privacy policy failed',
      errorText: l10n.workspaceGenericError,
      // #1914 — the version the server publishes, which is what this
      // screen shows; the shipped one only when the server has none.
      action: () => ref
          .read(profileRepositoryProvider)
          .acceptPrivacyPolicy(ref.read(requiredPrivacyVersionProvider)),
    );
    if (!ok) return;
    // #1650 — where the person was going, read BEFORE the refresh: the
    // router usually moves them there itself as the profile lands, and
    // spends the continuation on arrival — read afterwards it is gone.
    final next = ref.read(entryIntentsProvider)?.destination ?? kDefaultHome;
    ref.invalidate(myProfileProvider);
    // The router's redirect reads the refreshed profile and lets the
    // app through; the explicit go covers a refresh that lands late —
    // and only then: once the router has moved, this screen is history.
    await ref.read(myProfileProvider.future);
    if (!mounted || GoRouter.of(context).state.uri.path != '/consent') return;
    context.go(next);
  }
}
