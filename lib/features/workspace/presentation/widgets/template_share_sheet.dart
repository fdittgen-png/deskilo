// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/give_template_reach.dart';
import '../../domain/template_repository.dart';
import '../../domain/workspace_template.dart';
import '../../providers/template_search_providers.dart';
import '../../providers/workspace_providers.dart';
import '../template_words.dart';
import 'template_widen_dialog.dart';

/// Shows whom [t] is shared with, and the ways to share it: with a linked business, with every house of the own
/// organisation, or with an address. An address is taken as it is: the server never says whether an account is behind it.
Future<void> showTemplateShareSheet(BuildContext context, WidgetRef ref, WorkspaceTemplate t) async {
  await showTask<void>(context, size: TaskSize.standard, builder: (_) => TemplateShareSheet(template: t));
  ref.invalidate(workspaceTemplatesProvider);
}

/// Everything the sheet shows, read together: one failure is one failure, never an empty list.
typedef _Shared = ({List<String> addresses, TemplateAudiences audiences});

/// The body of the sheet that shares [template].
@visibleForTesting
class TemplateShareSheet extends ConsumerStatefulWidget {
  const TemplateShareSheet({super.key, required this.template});

  final WorkspaceTemplate template;

  @override
  ConsumerState<TemplateShareSheet> createState() => _TemplateShareSheetState();
}

class _TemplateShareSheetState extends ConsumerState<TemplateShareSheet> {
  final _email = TextEditingController();
  late Future<_Shared> _shared = _read();
  bool _busy = false;

  /// Whether the configuration is still for its owner alone, whoever stands in the list.
  late bool _private = widget.template.visibility == TemplateVisibility.private;

  TemplateRepository get _addresses => ref.read(workspaceRepositoryProvider);
  TemplateSharingRepository get _sharing => ref.read(templateSharingRepositoryProvider);
  String get _id => widget.template.id;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  /// Reads the addresses and the audiences.
  Future<_Shared> _read() async {
    final (addresses, audiences) = await (_addresses.workspaceTemplateGrantees(_id), _sharing.audiences(_id)).wait;
    return (addresses: addresses, audiences: audiences);
  }

  /// Reads again, after a change or a failure.
  void _again() => setState(() {
    _shared = _read();
  });

  /// Runs [action], once at a time, and shows what stands afterwards; [message] is for the trace of a failure.
  Future<bool> _change(String message, Future<void> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final done = await runGuarded(context, domain: 'workspace', message: message, action: action);
    if (!mounted) return done;
    setState(() => _busy = false);
    if (done) _again();
    return done;
  }

  /// Opens it to the people of the list, after the confirmation every wider reach asks for.
  Future<void> _open() async {
    var given = false;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'template visibility failed',
      action: () async => given = await ref.read(giveTemplateReachProvider).give(
        widget.template,
        TemplateVisibility.shared,
        confirm: (carried) async =>
            mounted && await showTemplateWidenDialog(context, inspection: carried, to: TemplateVisibility.shared),
      ),
    );
    if (given && mounted) setState(() => _private = false); // the list behind is read again when the sheet closes
  }

  /// Invites the address that was typed.
  Future<void> _invite() async {
    final address = _email.text.trim();
    if (!address.contains('@')) return;
    if (await _change('grant template failed', () => _addresses.grantWorkspaceTemplate(_id, address)) && mounted) {
      _email.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
      ),
      child: FutureBuilder<_Shared>(
        future: _shared,
        builder: (context, snap) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.libraryShareTitle(templateName(l10n, widget.template)),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                HelpDot(l10n.libraryTitle, anchor: HelpAnchor.exportLibraryShare),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (snap.error case final error? when snap.connectionState == ConnectionState.done)
              ReadFailureBanner(key: const ValueKey('share-unread'), error: error, onRetry: _again)
            else if (snap.data case final shared?) ...[
              if (_private) _stillPrivate(),
              ..._organisation(shared.audiences),
              ..._businesses(shared.audiences),
              Text(l10n.libraryShareHint, style: small),
              const SizedBox(height: AppSpacing.sm),
              if (shared.addresses.isEmpty && shared.audiences.given.isEmpty) Text(l10n.libraryShareNobody, style: small),
              for (final address in shared.addresses)
                _GivenTile(
                  id: address,
                  icon: Icons.mail_outline,
                  name: address,
                  onRemove: _busy
                      ? null
                      : () => _change(
                          'revoke template grant failed',
                          () => _addresses.revokeWorkspaceTemplateGrant(_id, address),
                        ),
                ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                key: const ValueKey('share-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                label: l10n.libraryShareEmail,
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(
                  key: const ValueKey('share-add'),
                  onPressed: _busy ? null : _invite,
                  child: Text(l10n.libraryShareAdd),
                ),
              ),
            ] else
              const LoadingView(),
          ],
        ),
      ),
    );
  }

  /// What a configuration for its owner alone says above the list, with the way to open it.
  Widget _stillPrivate() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(context.l10n.librarySharePrivate, key: const ValueKey('share-private')),
      TextButton(
        key: const ValueKey('share-open'),
        onPressed: _busy ? null : _open,
        child: Text(context.l10n.librarySharePrivateOpen),
      ),
      const SizedBox(height: AppSpacing.sm),
    ],
  );

  /// The one switch for every house of the own organisation, and an organisation this business has left.
  List<Widget> _organisation(TemplateAudiences audiences) {
    final l10n = context.l10n;
    final given = audiences.given.where((a) => a.organisation).toList();
    final standing = given.where((a) => a.holds).firstOrNull;
    final name = standing?.name ?? audiences.organisation?.name;
    return [
      if (name != null)
        AppSwitchRow(
          key: const ValueKey('share-organisation'),
          title: l10n.libraryShareOrganisation(name),
          subtitle: l10n.libraryShareOrganisationHint,
          value: standing != null,
          onChanged: _busy
              ? null
              : (_) => standing != null
                    ? _withdraw(standing)
                    : _change(
                        'share template with organisation failed',
                        () => _sharing.shareWithOrganisation(_id, audiences.organisation!.id),
                      ),
        ),
      for (final gone in given.where((a) => !a.holds))
        _GivenTile(
          id: gone.id,
          icon: Icons.domain_disabled_outlined,
          name: l10n.libraryShareOrganisation(gone.name),
          note: l10n.libraryShareOrganisationEnded,
          onRemove: _busy ? null : () => _withdraw(gone),
        ),
    ];
  }

  /// The businesses: those that have it, those whose link has ended, and those it can be given to.
  List<Widget> _businesses(TemplateAudiences audiences) {
    final l10n = context.l10n;
    final given = audiences.given.where((a) => !a.organisation).toList();
    if (given.isEmpty && audiences.businesses.isEmpty) return const [];
    return [
      const SizedBox(height: AppSpacing.sm),
      Text(l10n.libraryShareBusinesses, style: Theme.of(context).textTheme.titleSmall),
      Text(l10n.libraryShareBusinessesHint, style: Theme.of(context).textTheme.bodySmall),
      for (final a in given)
        _GivenTile(
          id: a.id,
          icon: a.holds ? Icons.storefront_outlined : Icons.link_off,
          name: a.name,
          note: a.holds ? null : l10n.libraryShareLinkEnded,
          onRemove: _busy ? null : () => _withdraw(a),
        ),
      for (final b in audiences.businesses)
        ListTile(
          key: ValueKey('share-business-${b.id}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.add),
          title: Text(b.name),
          subtitle: Text(l10n.libraryShareWithBusiness),
          enabled: !_busy,
          onTap: () => _change('share template with business failed', () => _sharing.shareWithBusiness(_id, b.id)),
        ),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  /// Takes the configuration back from [audience].
  Future<void> _withdraw(TemplateAudience audience) =>
      _change('withdraw template failed', () => _sharing.withdraw(_id, audience.id));
}

/// Somebody the configuration is shared with, with what is to be known about it and the button that takes it back.
class _GivenTile extends StatelessWidget {
  const _GivenTile({required this.id, required this.icon, required this.name, this.note, required this.onRemove});

  /// The address or the giving, which keys the tile.
  final String id;
  final IconData icon;
  final String name;
  final String? note;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('share-grantee-$id'),
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(name),
    subtitle: note == null ? null : Text(note!),
    trailing: IconButton(
      key: ValueKey('share-revoke-$id'),
      tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
      icon: const Icon(Icons.close),
      onPressed: onRemove,
    ),
  );
}
