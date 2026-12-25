// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business published to be reached by, on its own page: its addresses, its links and the people who answer.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_workspace.dart';
import 'place_look.dart';

class PublicWorkspaceContacts extends ConsumerWidget {
  const PublicWorkspaceContacts({super.key, required this.workspace, required this.answers, this.onChat});

  final PublicWorkspace workspace;

  /// Whether the people can be written to at all: not at a place that is no longer published.
  final bool answers;

  /// Writes to one of them; null on a preview, where there is nobody to write to.
  final void Function(PublicContact contact)? onChat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, place = workspace;
    final said = [
      for (final (sign, field) in [(Icons.mail_outline_rounded, 'email'), (Icons.call_outlined, 'phone')])
        if (place.text(field) case final text when text.isNotEmpty) MeSignLine(sign, child: SelectableText(text)),
    ];
    final links = [
      for (final (field, label) in [('website', l10n.portalWebsite), ('plan_url', l10n.portalPublicPlan)])
        if (place.text(field).isNotEmpty) _link(ref, field, label),
    ];
    if (said.isEmpty && links.isEmpty && place.contacts.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('public-workspace-contact-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.publicProfileContacts),
        for (final line in said) Padding(padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4), child: line),
        if (links.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
            child: Wrap(spacing: MeSpace.s1, children: links),
          ),
        for (final contact in place.contacts)
          MeEntry(
            title: contact.name,
            hue: placeHueOf(context, place),
            face: MeFace.person(contact.name),
            lines: [Text(contact.owner ? l10n.portalOwner : l10n.portalAdmin)],
            button: answers && contact.available && contact.userId != null
                ? IconButton(
                    key: ValueKey('public-workspace-chat-${contact.userId}'),
                    tooltip: l10n.portalChat,
                    icon: const Icon(Icons.chat_outlined),
                    onPressed: onChat == null ? null : () => onChat!(contact),
                  )
                : null,
          ),
      ],
    );
  }

  Widget _link(WidgetRef ref, String field, String label) => TextButton.icon(
    key: ValueKey('public-workspace-view-open-$field'),
    icon: const Icon(Icons.open_in_new_rounded),
    label: Text(label),
    onPressed: () {
      final uri = Uri.tryParse(workspace.text(field));
      if (uri != null && uri.scheme == 'https' && uri.userInfo.isEmpty) {
        unawaited(ref.read(linkLauncherProvider)(uri));
      }
    },
  );
}
