// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Once an order is sent, what was agreed on it goes to the supplier's articles. The order stays sent whatever comes of that.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../providers/agreed_articles_provider.dart';

/// Writes what was agreed on the sent order [orderId], and names the items that could not be written.
Future<void> rememberAgreedArticles(BuildContext context, WidgetRef ref, {required String workspaceId, required String orderId}) async {
  final failed = await ref.read(agreedArticlesProvider.notifier).remember(workspaceId, orderId);
  if (failed.isEmpty || !context.mounted) return;
  AppSnack.error(context, context.l10n.purchaseOrderRememberFailed(failed.join(', ')));
}
