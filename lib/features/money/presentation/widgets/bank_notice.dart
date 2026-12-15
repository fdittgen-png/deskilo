// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 -- what the last act on the bank statements came to, said where the
// statements are. The statements open in a modal sheet, and a snackbar raised
// from inside it is drawn on the page under the sheet, where nobody sees it: a
// refused file answered nothing and an import confirmed nothing. The result is
// part of the sheet's own content instead, and is announced.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/inline_banner.dart';

/// What an act on the bank statements came to; [failed] when it did not happen.
typedef BankNotice = ({String text, bool failed});

/// The result the statements of one business show, until the next act or
/// until they are closed.
final bankNoticeProvider = NotifierProvider.autoDispose
    .family<BankNoticeController, BankNotice?, String>(BankNoticeController.new);

/// Says and clears the result of [workspaceId]'s statements.
class BankNoticeController extends Notifier<BankNotice?> {
  BankNoticeController(this.workspaceId);

  final String workspaceId;

  @override
  BankNotice? build() => null;

  /// The act happened: [text] says what it did.
  void done(String text) => state = (text: text, failed: false);

  /// The act did not happen: [text] says why.
  void failed(String text) => state = (text: text, failed: true);

  /// A new act begins: what the last one came to is no longer the answer.
  void clear() => state = null;
}

/// The result of the last act on [workspaceId]'s statements, in the content of
/// the place that shows them; nothing while there is none.
class BankNoticeRegion extends ConsumerWidget {
  const BankNoticeRegion({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A result that arrives while the list is scrolled is brought into view.
    ref.listen(bankNoticeProvider(workspaceId), (_, next) {
      if (next == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Scrollable.ensureVisible(context, alignment: 0.5);
      });
    });
    final notice = ref.watch(bankNoticeProvider(workspaceId));
    if (notice == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: InlineBanner(
        key: const ValueKey('bank-notice'),
        icon: notice.failed ? Icons.error_outline : Icons.check_circle_outline,
        text: notice.text,
        severity: notice.failed ? InlineBannerSeverity.error : InlineBannerSeverity.info,
      ),
    );
  }
}
