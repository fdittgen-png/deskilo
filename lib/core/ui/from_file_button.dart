// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The second way out of an empty list: the records are in a file of another system. The first one, making a record by
// hand, is the list's own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/context_l10n.dart';
import '../navigation/from_file_page.dart';
import '../theme/app_spacing.dart';

/// Opens the page that brings [records] from a file; nothing for whoever may not bring them.
class FromFileButton extends ConsumerWidget {
  /// The button under the sentence of an empty list of [records].
  const FromFileButton(this.records, {super.key});

  /// What the empty list holds.
  final FromFile records;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(fromFilePageProvider(records));
    if (page == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: OutlinedButton.icon(
        key: ValueKey('from-file-${records.name}'),
        icon: const Icon(Icons.upload_file_outlined),
        label: Text(context.l10n.featureDataTakeOnTitle),
        onPressed: () => context.push(page),
      ),
    );
  }
}

/// What an empty table of [records] says, with the way to a file under it for whoever may bring them.
class EmptyOrFromFile extends StatelessWidget {
  /// The sentence [says] and the button of [records].
  const EmptyOrFromFile(this.records, {required this.says, super.key});

  /// What the table holds.
  final FromFile records;

  /// The table's own sentence.
  final Widget says;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, children: [says, FromFileButton(records)]),
    ),
  );
}
