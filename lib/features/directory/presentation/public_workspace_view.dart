// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/secondary_federation.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/public_network/public_network_negotiator.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/kit/copy_value.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/open_modal.dart';
import '../../../core/ui/server_label.dart';
import '../../auth/providers/auth_providers.dart';
import '../../workspace/domain/known_business_kind.dart';
import '../domain/public_workspace.dart';
import '../providers/admission_requests_provider.dart';
import '../providers/directory_providers.dart';
import '../providers/discovery_listing_providers.dart';
import 'connect_with_identity_sheet.dart';
import 'messenger/inquiry_sheet.dart';
import 'place_look.dart';
import 'public_profile_facts.dart';
import 'public_profile_refresh_notice.dart';
import 'public_services_section.dart';
import 'public_workspace_contacts.dart';
import 'saved_place_button.dart';
import 'space_offers.dart';
import 'workspace_feedback.dart';

/// The page of a listed place: what it is, what can be done there, what it offers and how it is reached. It stands on a page
/// of its own, or in Me's peek beside what the person was looking at.
class PublicWorkspaceView extends ConsumerWidget {
  const PublicWorkspaceView({
    super.key,
    required this.workspace,
    this.preview = false,
    this.inPeek = false,
  });
  final PublicWorkspace workspace;

  /// Whether the business looks at its own page before others do: nothing can be asked from it.
  final bool preview;

  /// Whether it stands in Me's peek, which is put away and not gone back from.
  final bool inPeek;

  /// Whether [workspace]'s server can be used for [action] now. A server
  /// this account is not connected to opens the identity sheet (#1834);
  /// [_Connection.now] tells the caller it was connected just now.
  Future<_Connection> _connected(
    BuildContext context,
    WidgetRef ref,
    SecondaryConnectAction action,
  ) async {
    if (ref.read(authStateProvider).value == null) {
      await context.push(Routes.auth);
      return _Connection.none;
    }
    final registry = ref.read(connectedInstallationsProvider);
    if (workspace.source == registry.origin) return _Connection.already;
    final sources = await ref.read(connectedSourcesProvider.future);
    if (!context.mounted) return _Connection.none;
    if (sources.any((s) => s.endpoint.url == workspace.source)) {
      return _Connection.already;
    }
    final connected = await ConnectWithIdentitySheet.show(
      context,
      SecondaryConnectIntent(
        target: BackendEndpoint(workspace.source, workspace.key),
        workspaceId: workspace.id,
        action: action,
      ),
    );
    if (connected) {
      ref
        ..invalidate(connectedSourcesProvider)
        ..invalidate(discoveryListingProvider);
    }
    return connected ? _Connection.now : _Connection.none;
  }

  /// #1834 — connecting is not asking to join: a request made right after
  /// connecting is confirmed once more, with the space's name.
  Future<bool> _confirmApply(BuildContext context) async {
    final l = context.l10n;
    return await showAppDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            key: const ValueKey('identity-connect-confirm-apply'),
            title: Text(l.identityConnectConfirmApply(workspace.name)),
            content: Text(l.identityConnectConfirmApplyBody),
            actions: [
              TextButton(
                key: const ValueKey('identity-connect-cancel-send'),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
              FilledButton(
                key: const ValueKey('identity-connect-send'),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l.identityConnectSend),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> _chat(
    BuildContext context,
    WidgetRef ref,
    PublicWorkspace workspace,
    PublicContact contact,
  ) async {
    if (await _connected(context, ref, SecondaryConnectAction.contact) ==
            _Connection.none ||
        !context.mounted) {
      return;
    }
    await context.push(
      Uri(
        path: '/account-messages',
        queryParameters: {
          'source': workspace.source,
          'recipient': contact.userId,
          'name': contact.name,
        },
      ).toString(),
    );
  }

  Future<void> _writeToHosts(
    BuildContext context,
    WidgetRef ref,
    PublicWorkspace workspace, {
    PublicService? about,
  }) async {
    if (await _connected(context, ref, SecondaryConnectAction.inquiry) ==
            _Connection.none ||
        !context.mounted) {
      return;
    }
    await showInquirySheet(context, workspace, about: about);
  }

  /// #3554 — whether the hosts can be written to from here: not where the
  /// business says it takes no inquiries (an older installation that does
  /// not say keeps the message, as before).
  bool _takesInquiries(PublicWorkspace workspace, {required bool withdrawn}) =>
      !preview && !withdrawn && workspace.takesInquiries != false;

  /// True when the server took the request.
  Future<bool> _apply(
    BuildContext context,
    WidgetRef ref,
    PublicWorkspace workspace,
  ) async {
    final l = context.l10n;
    // The container outlives the page: My spaces is refreshed either way.
    final container = ProviderScope.containerOf(context);
    final connection = await _connected(
      context,
      ref,
      SecondaryConnectAction.apply,
    );
    if (connection == _Connection.none || !context.mounted) return false;
    if (connection == _Connection.now && !await _confirmApply(context)) {
      return false;
    }
    if (!context.mounted) return false;
    // #1847 B — an action this app could not negotiate with that
    // server is refused before anything is sent; say so once.
    PublicActionRefusal? refusal;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'request public workspace profile failed',
      errorText: l.portalActionFailed,
      action: () async {
        try {
          await ref.read(directoryActionsProvider).apply(workspace);
        } on PublicActionRefusal catch (r, st) {
          if (r.reason == PublicRefusalReason.unreachable) {
            Error.throwWithStackTrace(r, st);
          }
          refusal = r;
        }
      },
    );
    if (refusal != null) {
      TraceLogger.instance.warn(
        'workspace',
        'request public workspace profile not negotiated: ${refusal!.reason.name}',
      );
      if (context.mounted) {
        AppSnack.error(context, l.portalActionNotNegotiated);
      }
      return false;
    }
    if (ok) {
      // #3683 -- My spaces and "Needs you" show the request at once.
      container.read(admissionRequestsSentProvider.notifier).sent();
    }
    if (ok && context.mounted) {
      AppSnack.success(context, l.portalRequestSent);
    }
    return ok;
  }

  /// A coworking space, or a business whose installation publishes no kind
  /// (the page's words before kinds existed).
  bool _coworking(PublicWorkspace workspace) =>
      workspace.kinds.isEmpty || KnownBusinessKind.fromCode(workspace.kinds.first) == KnownBusinessKind.coworking;

  /// ONE filled action, the inquiry and what asking shares.
  List<Widget> _actions(
    BuildContext context,
    WidgetRef ref,
    PublicWorkspace workspace, {
    required bool withdrawn,
  }) {
    final l = context.l10n;
    return [
      // #1823 — what the space offers: ONE filled action (enter, or ask to
      // join), then #1824's inquiry addressed to the space (read by its host
      // roster, which the sheet shows before anything is written; a space
      // that switched `spaceInquiries` off answers no roster).
      if (!preview && !withdrawn) ...[
        SpaceOffers(
          workspace: workspace,
          onRequest: () => _apply(context, ref, workspace),
          contact: _takesInquiries(workspace, withdrawn: withdrawn)
              ? (
                  label: _coworking(workspace)
                      ? l.spaceMessageSpace
                      : l.placePreviewContact,
                  open: () => _writeToHosts(context, ref, workspace),
                  primary:
                      workspace.takesInquiries == true &&
                      workspace.services.isNotEmpty,
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
          child: Text(
            l.spacePreviewPrivacy,
            key: const ValueKey('public-workspace-privacy'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
          ),
        ),
      ],
    ];
  }

  /// Where it is, on which server it lives and who runs it, a quiet line each.
  Widget _where(BuildContext context, PublicWorkspace workspace) {
    final l = context.l10n, address = workspace.text('address');
    final runBy = switch (PublicHostType.fromWire(workspace.text('host_type'))) {
      PublicHostType.association => l.spaceRunByAssociation,
      PublicHostType.company => l.spaceRunByCompany,
      PublicHostType.person => l.spaceRunByPerson,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MeTokens.of(context).secondaryText),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (address.isNotEmpty)
              CopyValue(
                value: address,
                child: MeSignLine(
                  Icons.location_on_outlined,
                  child: Text(address, key: const ValueKey('public-workspace-address')),
                ),
              ),
            if (workspace.source.isNotEmpty)
              MeSignLine(
                Icons.dns_outlined,
                child: Text(
                  serverLabel(l, workspace.source),
                  key: const ValueKey('public-workspace-installation'),
                ),
              ),
            MeSignLine(
              Icons.badge_outlined,
              child: Text(runBy, key: const ValueKey('public-workspace-run-by')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    // #1847 — the card is read again from its installation, anonymously:
    // what the owner publishes NOW, and nothing to act on once withdrawn.
    // A preview of one's own page, or a source that cannot be reached,
    // keeps the card it was opened with.
    final live = preview || this.workspace.source.isEmpty
        ? null
        : ref.watch(
            publicWorkspaceDetailProvider(
              this.workspace.source,
              this.workspace.key,
              this.workspace.id,
            ),
          );
    final withdrawn = live is AsyncData<PublicWorkspace?> && live.value == null;
    final workspace = live?.value ?? this.workspace;
    final asks = _takesInquiries(workspace, withdrawn: withdrawn);
    final told = ListView(
      padding: const EdgeInsets.only(bottom: MeSpace.s8),
      children: [
        for (final part in [
          PlacePicture(workspace),
          _where(context, workspace),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
            child: WorkspaceFeedback(workspace: workspace, full: true),
          ),
          PublicProfileRefreshNotice(workspace: this.workspace, state: live),
          if (withdrawn)
            MeNotice(
              key: const ValueKey('public-workspace-withdrawn'),
              icon: Icons.location_off_outlined,
              text: l.portalNoLongerPublished,
            ),
          ..._actions(context, ref, workspace, withdrawn: withdrawn),
          PublicServicesSection(
            services: workspace.services,
            hue: placeHueOf(context, workspace),
            onAsk: asks ? (service) => _writeToHosts(context, ref, workspace, about: service) : null,
          ),
          PublicProfileFacts(workspace: workspace),
          PublicWorkspaceContacts(
            workspace: workspace,
            answers: !withdrawn,
            onChat: preview ? null : (contact) => unawaited(_chat(context, ref, workspace, contact)),
          ),
        ])
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
              child: part,
            ),
          ),
      ],
    );
    final face = PlaceFace(workspace, keys: 'public-workspace'), about = Text(placeTownAndKind(l, workspace));
    final mark = SavedPlaceButton(
      workspace: workspace,
      iconOnly: true,
      enabled: !preview,
      keyPrefix: 'public-workspace-bookmark-',
    );
    final reading = live?.isLoading ?? false;
    return inPeek
        // a page in the peek has a Scaffold of its own, for what is said about what was asked from it
        ? Scaffold(
            backgroundColor: Colors.transparent,
            body: MeSheet(
              title: workspace.name,
              face: face,
              about: about,
              tools: [mark],
              closeKey: const ValueKey('public-workspace-close'),
              fills: true,
              reading: reading,
              child: told,
            ),
          )
        : MePage(
            title: workspace.name,
            face: face,
            about: about,
            mark: mark,
            back: PageBackButton.fallback(context),
            said: [
              // only a preview says what it is
              if (preview)
                MeNotice(
                  key: const ValueKey('public-workspace-preview'),
                  icon: Icons.visibility_outlined,
                  color: MeTokens.of(context).accent,
                  text: l.portalPreview,
                ),
            ],
            reading: reading,
            child: told,
          );
  }
}

/// Whether a server can be used: not at all, already, or connected now.
enum _Connection { none, already, now }
