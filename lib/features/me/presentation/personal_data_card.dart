// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C2 — My data › Personal information: the personal part of my data
// as my personal home holds it, with no workspace. It says what the home
// answered (how many conversations, messages and workspaces it names),
// that each workspace's records are not part of it, and offers the very
// answer as a file through the platform's truthful delivery. Its state is
// its own: a home that does not answer, refuses or has no such reader is
// named here, and the finances and reservations views are not touched.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/personal_export.dart';
import '../providers/me_providers.dart';

/// The words for a personal export that did not come.
String _personalExportProblem(AppLocalizations l10n, Object error) =>
    switch (error) {
      PersonalExportRefused(failure: PersonalExportFailure.unsupported) =>
        l10n.meDataPersonalUnsupported,
      PersonalExportRefused(failure: PersonalExportFailure.forbidden) =>
        l10n.meDataPersonalForbidden,
      PersonalExportRefused(failure: PersonalExportFailure.malformed) =>
        l10n.meDataPersonalMalformed,
      _ => l10n.meDataPersonalFailed,
    };

class PersonalDataCard extends ConsumerStatefulWidget {
  const PersonalDataCard({super.key});

  @override
  ConsumerState<PersonalDataCard> createState() => _PersonalDataCardState();
}

class _PersonalDataCardState extends ConsumerState<PersonalDataCard> {
  bool _delivering = false;

  Future<void> _deliver(PersonalExport export) async {
    if (_delivering) return;
    setState(() => _delivering = true);
    // #4810 -- the button comes back whatever the delivery does, a throw included
    final FileDelivery delivery;
    try {
      delivery = await deliverFile(
        context,
        ref,
        bytes: export.bytes(),
        fileName: export.fileName,
      );
    } finally {
      if (mounted) setState(() => _delivering = false);
    }
    if (!mounted) return;
    announceFileDelivery(context, delivery, retry: () => _deliver(export));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final answer = ref.watch(personalExportProvider);
    final export = answer.value;
    final Widget state;
    if (answer.isLoading && !answer.hasValue) {
      state = const Padding(
        padding: EdgeInsets.all(MeSpace.s4),
        child: LinearProgressIndicator(
          key: ValueKey('me-data-personal-loading'),
        ),
      );
    // #4414 kept: a typed export refusal is worded as itself
    } else if (answer.hasError) {
      final error = answer.error!;
      final unsupported =
          error is PersonalExportRefused &&
          error.failure == PersonalExportFailure.unsupported;
      state = MeNotice(
        key: ValueKey(
          unsupported
              ? 'me-data-personal-unavailable'
              : 'me-data-personal-failed',
        ),
        text: _personalExportProblem(l10n, error),
        action: unsupported ? null : l10n.commonRetry,
        actionKey: const ValueKey('me-data-personal-retry'),
        onAction: () => ref.invalidate(personalExportProvider),
      );
    } else if (export != null) {
      state = Padding(
        key: const ValueKey('me-data-personal-loaded'),
        padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: MeSpace.s3,
          children: [
            Text(
              l10n.meDataPersonalSummary(
                export.conversations,
                export.messages,
                export.workspaces,
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('me-data-personal-export'),
              onPressed: _delivering ? null : () => _deliver(export),
              icon: const Icon(Icons.download_outlined),
              label: Text(l10n.meDataPersonalExport),
            ),
          ],
        ),
      );
    } else {
      state = const SizedBox.shrink();
    }
    return Column(
      key: const ValueKey('me-data-personal'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.meDataPersonalTitle),
        FileScope(l10n.meDataPersonalScope),
        state,
      ],
    );
  }
}

/// What a file holds, under its heading.
class FileScope extends StatelessWidget {
  const FileScope(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
    child: MeReadingColumn(
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
      ),
    ),
  );
}
