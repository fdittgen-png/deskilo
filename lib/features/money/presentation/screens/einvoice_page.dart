// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/form_scroll.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../providers/money_workspace_seam.dart';
import '../widgets/einvoice_inbox_part.dart';
import 'einvoice_config_screen.dart';

/// Electronic invoicing at its one address, for two kinds of people: whoever keeps the connections gets the platform's
/// settings, whoever only sees the finances the received invoices.
class EInvoicePage extends ConsumerWidget {
  const EInvoicePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(myPermissionsProvider);
    // no rights at all: they are not read yet, so neither page is the right one
    if (rights.isEmpty) return const Scaffold(body: LoadingView());
    return rights.contains(WorkspacePermission.manageIntegrations)
        ? const EInvoiceConfigScreen()
        : const ReceivedEInvoicesScreen();
  }
}

/// The received invoices alone, without the platform they came through: nothing here asks for its state, and there is
/// nothing to save.
class ReceivedEInvoicesScreen extends StatelessWidget {
  const ReceivedEInvoicesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pageBar(context, title: context.l10n.eInvoiceInboxPageTitle),
    body: const FormScroll(padding: AppSpacing.gutterAll, children: [EInvoiceInboxPart()]),
  );
}
