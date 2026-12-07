// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- one account as a task (a side panel at the desk, a sheet on a phone): adding and editing are two titled
// tasks, each with Cancel. Code beside type, name, takes postings; each problem under its field, checked before
// sending; a refused save keeps what was typed and says why. Once an entry kind books to the account, its code, type and
// postings are read-only with their reason; an account none uses can be removed, after a question.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import 'book_chart_words.dart';

const _code = 'code';
const _name = 'name';

/// [account] of [issuerSiteId] (null: a new one) as a task; it answers true when it was saved or removed.
class BookAccountTask extends ConsumerStatefulWidget {
  const BookAccountTask({
    super.key,
    required this.workspaceId,
    required this.issuerSiteId,
    required this.mappings,
    this.account,
  });

  final String workspaceId;
  final String issuerSiteId;

  /// Every mapping read: an account any version points at keeps its shape.
  final List<BookMapping> mappings;
  final BookAccount? account;

  /// Opens the task beside the page at the desk, as a sheet on a phone.
  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<BookAccountTask> createState() => _BookAccountTaskState();
}

class _BookAccountTaskState extends ConsumerState<BookAccountTask> {
  late final _fields = FormControllers({_code: widget.account?.code ?? '', _name: widget.account?.name ?? ''});
  late var _type = widget.account?.type ?? AccountType.asset;
  late var _posting = widget.account?.isPosting ?? true;
  late final _locked = widget.account != null && bookAccountInUse(widget.account!, widget.mappings);
  String? _refusedCode;

  BookAccount _draft() => BookAccount(
    id: widget.account?.id ?? '',
    workspaceId: widget.workspaceId,
    issuerSiteId: widget.issuerSiteId,
    code: _fields[_code].text.trim(),
    name: _fields[_name].text.trim(),
    type: _type,
    isPosting: _posting,
    origin: widget.account?.origin ?? AccountOrigin.manual,
    revision: widget.account?.revision ?? 0,
  );

  Future<String?> _save() async {
    final l10n = context.l10n;
    _refusedCode = null;
    final outcome = await ref.read(bookProfileCommandsProvider).saveAccount(_draft());
    if (outcome == BookSaveOutcome.codeTaken) _refusedCode = l10n.bookAccountCodeTaken;
    final words = bookSaveWords(l10n, outcome);
    if (words != null) return words;
    ref.invalidate(bookChartProvider);
    if (mounted) AppSnack.success(context, l10n.bookAccountSaved);
    return null;
  }

  /// Asks, then removes the account; the task closes on a removal and says a refusal.
  Future<void> _remove(BookAccount account) async {
    final l10n = context.l10n;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.bookAccountRemoveTitle(account.code)),
        content: Text(l10n.bookAccountRemoveBody),
        actions: [
          TextButton(
            key: const ValueKey('book-account-remove-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('book-account-remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.bookAccountRemove),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final outcome = await ref.read(bookProfileCommandsProvider).removeAccount(account, mappings: widget.mappings);
    if (!mounted) return;
    final words = bookSaveWords(l10n, outcome);
    if (words != null) {
      AppSnack.error(context, words);
      return;
    }
    ref.invalidate(bookChartProvider);
    AppSnack.success(context, l10n.bookAccountRemoved);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = widget.account;
    return AppFormSheet(
      title: account == null ? l10n.bookAccountAdd : l10n.bookAccountEditTitle(account.code),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('book-account-save'),
      onDispose: _fields.dispose,
      validate: () => _problems(l10n, _draft()),
      refusedFields: () => {_code: ?_refusedCode},
      onSubmit: _save,
      builder: (context, refresh) => [
        if (_locked)
          InlineBanner(
            key: const ValueKey('book-account-locked'),
            icon: Icons.lock_outline,
            severity: InlineBannerSeverity.info,
            text: l10n.bookAccountLocked,
          ),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            SizedBox(
              width: 160,
              child: AppTextField(
                key: const ValueKey('book-account-code'),
                controller: _fields[_code],
                fieldKey: _code,
                label: l10n.bookAccountCode,
                enabled: !_locked,
              ),
            ),
            SizedBox(
              width: 220,
              child: AppDropdownField<AccountType>(
                key: const ValueKey('book-account-type'),
                label: l10n.bookAccountType,
                value: _type,
                items: [for (final t in AccountType.values) (t, bookAccountTypeLabel(l10n, t))],
                onChanged: _locked ? null : (t) => _type = t ?? _type,
              ),
            ),
          ],
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('book-account-name'),
          controller: _fields[_name],
          fieldKey: _name,
          label: l10n.bookAccountName,
        ),
        const FormGap(),
        if (_locked)
          ListTile(
            key: const ValueKey('book-account-posting'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.bookAccountPosting),
            trailing: Icon(_posting ? Icons.check : Icons.remove),
          )
        else
          AppSwitchRow(
            key: const ValueKey('book-account-posting'),
            title: l10n.bookAccountPosting,
            value: _posting,
            onChanged: (v) {
              _posting = v;
              refresh();
            },
          ),
        if (account != null && !_locked)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('book-account-remove'),
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.bookAccountRemove),
              onPressed: () => _remove(account),
            ),
          ),
      ],
    );
  }
}

/// The problems of [draft], under their fields.
FieldErrors _problems(AppLocalizations l10n, BookAccount draft) => {
  for (final p in validateBookAccount(draft))
    switch (p) {
      BookAccountProblem.invalidCode => _code,
      BookAccountProblem.nameMissing || BookAccountProblem.nameTooLong => _name,
    }: switch (p) {
      BookAccountProblem.invalidCode => l10n.bookAccountCodeInvalid,
      BookAccountProblem.nameMissing => l10n.bookAccountNameRequired,
      BookAccountProblem.nameTooLong => l10n.bookAccountNameTooLong(bookAccountNameMax),
    },
};
