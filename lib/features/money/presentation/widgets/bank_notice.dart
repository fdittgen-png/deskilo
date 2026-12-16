// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 -- what the last act on the bank statements came to, said where the
// statements are. The statements open in a modal sheet, and a snackbar raised
// from inside it is drawn on the page under the sheet, where nobody sees it: a
// refused file answered nothing and an import confirmed nothing. The result is
// part of the place's own content instead, and is announced. It names the
// file it is about, and after an import it carries the statement, so the page
// offers its movements to map.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';

/// What an act on the bank statements came to; [failed] when it did not
/// happen. [file] is the file it is about, when there is one; [statementId]
/// the statement an import made or met again.
typedef BankNotice = ({String text, bool failed, String? file, String? statementId});

/// The result the statements of one business show, until the next act or
/// until they are closed.
final bankNoticeProvider = NotifierProvider.autoDispose
    .family<BankNoticeController, BankNotice?, String>(BankNoticeController.new);

/// Says and clears the result of [workspaceId]'s statements.
class BankNoticeController extends Notifier<BankNotice?> {
  BankNoticeController(this.workspaceId);

  final String workspaceId;

  /// The file the act under way is about.
  String? _file;

  @override
  BankNotice? build() => null;

  /// An import of [file] begins: what the last act came to is no longer the
  /// answer, and what this one comes to is said of this file.
  void begin(String file) {
    _file = file.isEmpty ? null : file;
    state = null;
  }

  /// The act happened: [text] says what it did, [statementId] names the
  /// statement it imported.
  void done(String text, {String? statementId}) =>
      state = (text: text, failed: false, file: _file, statementId: statementId);

  /// The act did not happen: [text] says why. What the person is told is
  /// written to the trace here, so no failure is said without its entry
  /// there, whatever led to it (a refusal has no exception of its own).
  void failed(String text) {
    TraceLogger.instance.warn('money', 'bank statements, said to the person: ${_file == null ? '' : '$_file: '}$text');
    state = (text: text, failed: true, file: _file, statementId: null);
  }

  /// A new act begins: what the last one came to is no longer the answer.
  void clear() {
    _file = null;
    state = null;
  }
}

/// The result of the last act on [workspaceId]'s statements, in the content of
/// the place that shows them; nothing while there is none.
class BankNoticeRegion extends ConsumerWidget {
  const BankNoticeRegion({required this.workspaceId, this.onMap, super.key});

  final String workspaceId;

  /// Opens the movements of the statement an import just made, to map them;
  /// null where the place has no such door.
  final ValueChanged<String>? onMap;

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
    final l10n = context.l10n;
    final file = notice.file;
    // The sentence can be selected: an address in it is copied, not retyped.
    final banner = Semantics(
      liveRegion: true,
      child: SelectionArea(
        child: InlineBanner(
          key: const ValueKey('bank-notice'),
          icon: notice.failed ? Icons.error_outline : Icons.check_circle_outline,
          text: file == null ? notice.text : l10n.bankFileSaid(file, notice.text),
          severity: notice.failed ? InlineBannerSeverity.error : InlineBannerSeverity.info,
        ),
      ),
    );
    final statementId = notice.statementId;
    final map = onMap;
    if (statementId == null || map == null) return banner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        banner,
        const FormGap(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonalIcon(
            key: const ValueKey('bank-notice-map'),
            onPressed: () => map(statementId),
            icon: const Icon(Icons.rule_outlined),
            label: Text(l10n.bankNoticeMap),
          ),
        ),
      ],
    );
  }
}
