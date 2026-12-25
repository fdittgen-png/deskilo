// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../../../../core/backend/federation_handoff.dart' show AuthErrorCode;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/row_sign.dart';
import '../../application/federation_handoff_controller.dart';
import '../../domain/auth_outcome.dart';
import '../../domain/social_provider.dart';
import '../../providers/auth_providers.dart';
import '../widgets/federation_handoff_panel.dart';

/// Linked accounts (0051): the identities attached to my account — the
/// e-mail credential plus any social provider. Linking runs the same
/// browser OAuth flow as sign-in; afterwards either credential opens
/// this account. Unlink is refused server-side for the last identity.
class LinkedAccountsScreen extends ConsumerStatefulWidget {
  const LinkedAccountsScreen({super.key});

  @override
  ConsumerState<LinkedAccountsScreen> createState() =>
      _LinkedAccountsScreenState();
}

class _LinkedAccountsScreenState
    extends ConsumerState<LinkedAccountsScreen> with WidgetsBindingObserver {
  List<LinkedIdentity>? _identities;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final repository = ref.read(authRepositoryProvider);
    final account = repository.currentUserId;
    try {
      final identities = await repository.linkedIdentities();
      if (mounted && repository.currentUserId == account &&
          identical(ref.read(authRepositoryProvider), repository)) {
        setState(() => _identities = identities);
      }
    } on Object catch (e, st) {
      TraceLogger.instance.error('auth', 'identities load failed',
          error: e, stackTrace: st);
      if (mounted && repository.currentUserId == account &&
          identical(ref.read(authRepositoryProvider), repository)) {
        setState(() => _identities = const []);
      }
    }
  }

  Future<void> _link(SocialProvider provider) async {
    final l10n = context.l10n;
    try {
      await ref.read(authRepositoryProvider).linkSocial(provider);
      if (!mounted) return;
      AppSnack.success(
        context,
        l10n.linkedAccountsLinkStarted,
      );
      await _load();
    } on AuthException catch (e, st) {
      TraceLogger.instance
          .error('auth', 'link failed', error: e, stackTrace: st);
      if (!mounted) return;
      // The server's own error CODE decides what to say: a provider that
      // is off, linking that is off, an identity that belongs elsewhere —
      // or, for anything else, the code itself, so it can be reported.
      final code = e.code;
      final text = switch (AuthErrorCode.fromWire(code)) {
        AuthErrorCode.providerDisabled ||
        AuthErrorCode.oauthProviderNotSupported =>
          l10n.authSocialUnavailable(provider.label),
        AuthErrorCode.manualLinkingDisabled =>
          l10n.authLinkManualDisabled,
        AuthErrorCode.identityAlreadyExists =>
          l10n.authLinkAlreadyUsed(provider.label),
        _ =>
          l10n.authLinkFailed(provider.label, code ?? e.statusCode ?? 'unknown'),
      };
      AppSnack.error(context, text);
    }
  }

  Future<void> _unlink(LinkedIdentity identity) async {
    final l10n = context.l10n;
    try {
      await ref.read(authRepositoryProvider).unlinkIdentity(identity);
      await _load();
    } on Object catch (e, st) {
      TraceLogger.instance
          .error('auth', 'unlink failed', error: e, stackTrace: st);
      if (!mounted) return;
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(authFeedbackProvider, (_, value) {
      final outcome = value.value?.outcome;
      if (outcome == AuthOutcome.authenticated) {
        ref.invalidate(myDatabaseCapabilitiesProvider);
        unawaited(_load());
      }
      // #1648 — a refusal is worded by the handoff section, with its own
      // next action, not by a generic credentials snack.
    });
    final identities = _identities;
    final linkedProviders = {
      for (final i in identities ?? const <LinkedIdentity>[])
        SocialProvider.fromWire(i.provider),
    };
    final available = [
      for (final provider in ref.watch(availableSocialProvidersProvider).value ?? const <SocialProvider>[])
        if (!linkedProviders.contains(provider)) provider,
    ];
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.linkedAccountsTitle,
      ),
      body: identities == null
          ? const LoadingView()
          // #4795 -- what is linked and what can be, each a section with its name beside it at the desk.
          : SectionedPage(
              id: 'linked-accounts',
              header: [
                Text(
                  l10n.linkedAccountsIntro,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              sections: [
                PageSection(
                  id: 'linked',
                  title: l10n.linkedAccountsSectionLinked,
                  children: [
                    for (final identity in identities)
                    ListTile(
                      leading: const RowSign(Icons.verified_user_outlined),
                      title: Text(
                        SocialProvider.fromWire(identity.provider)?.label ??
                            switch (IdentityKind.fromWire(identity.provider)) {
                              IdentityKind.email => l10n.authEmailLabel,
                              IdentityKind.unknown => identity.provider,
                            },
                      ),
                      subtitle: Text(
                        l10n.linkedAccountsLinked,
                      ),
                      trailing: identities.length > 1
                          ? TextButton(
                              key: ValueKey('unlink-${identity.provider}'),
                              onPressed: () => _unlink(identity),
                              child: Text(
                                l10n.linkedAccountsUnlink,
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
                if (available.isNotEmpty)
                  PageSection(
                    id: 'available',
                    title: l10n.linkedAccountsSectionAvailable,
                    children: [
                      for (final provider in available)
                    if (provider == SocialProvider.deskilo &&
                        ref.watch(federationHandoffAvailableProvider))
                      const Padding(
                        padding: AppSpacing.gutterAll,
                        child: FederationHandoffSection(link: true),
                      )
                    else
                      ListTile(
                        leading: const RowSign(Icons.person_add_alt),
                        title: Text(provider.label),
                        trailing: FilledButton.tonal(
                          key: ValueKey('link-${provider.name}'),
                          onPressed: () => _link(provider),
                          child: Text(
                            l10n.linkedAccountsLink,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}
