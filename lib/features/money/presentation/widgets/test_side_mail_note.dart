// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Said before the tap that sends: from the test side of a business a mail goes to whoever sends it, never to the customer
// or the supplier. The server replaces the address; the page only says so, and only where the server does it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../providers/money_workspace_seam.dart';

/// The line that says where a mail of the test side goes; nothing where it goes to the customer or the supplier.
class TestSideMailNote extends ConsumerWidget {
  /// Beside the button that mails one document; [name] is who would get it on the live side, as the page shows it.
  const TestSideMailNote({required String this.name, super.key});

  /// Beside the button that mails several customers at once.
  const TestSideMailNote.several({super.key}) : name = null;

  /// The customer or the supplier; null for several of them.
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(mailsComeToSenderProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final shown = name?.trim() ?? '';
    return Text(
      shown.isEmpty ? l10n.testSideMailsToYou : l10n.testSideMailToYou(shown),
      key: const ValueKey('test-side-mail'),
    );
  }
}
