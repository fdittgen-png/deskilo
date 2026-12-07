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
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import 'book_chart_words.dart';

/// Opens [account] of [issuerSiteId] (null: a new one) as a task; true when it was saved or removed.
Future<bool> openBookAccountTask(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required String issuerSiteId,
  required List<BookMapping> mappings,
  BookAccount? account,
}) async {
  final l10n = context.l10n;
  final fields = FormControllers({'code': account?.code ?? '', 'name': account?.name ?? ''});
  final form = _AccountForm(account: account, locked: account != null && bookAccountInUse(account, mappings));
  BookAccount draft() => BookAccount(
    id: account?.id ?? '',
    workspaceId: workspaceId,
    issuerSiteId: issuerSiteId,
    code: fields['code'].text.trim(),
    name: fields['name'].text.trim(),
    type: form.type,
    isPosting: form.posting,
    origin: account?.origin ?? AccountOrigin.manual,
    revision: account?.revision ?? 0,
  );
  String? refusedCode;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: account == null ? l10n.bookAccountAdd : l10n.bookAccountEditTitle(account.code),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('book-account-save'),
      onDispose: fields.dispose,
      validate: () => _problems(l10n, draft()),
      refusedFields: () => {'code': ?refusedCode},
      onSubmit: () async {
        refusedCode = null;
        final outcome = await ref.read(bookProfileCommandsProvider).saveAccount(draft());
        if (outcome == BookSaveOutcome.codeTaken) refusedCode = l10n.bookAccountCodeTaken;
        final words = bookSaveWords(l10n, outcome);
        if (words != null) return words;
        ref.invalidate(bookChartProvider);
        if (context.mounted) AppSnack.success(context, l10n.bookAccountSaved);
        return null;
      },
      builder: (context, refresh) => [
        if (form.locked)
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
                controller: fields['code'],
                fieldKey: 'code',
                label: l10n.bookAccountCode,
                enabled: !form.locked,
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<AccountType>(
                key: const ValueKey('book-account-type'),
                initialValue: form.type,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.bookAccountType),
                items: [
                  for (final t in AccountType.values)
                    DropdownMenuItem(value: t, child: Text(bookAccountTypeLabel(l10n, t))),
                ],
                onChanged: form.locked ? null : (t) => form.type = t ?? form.type,
              ),
            ),
          ],
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('book-account-name'),
          controller: fields['name'],
          fieldKey: 'name',
          label: l10n.bookAccountName,
        ),
        SwitchListTile(
          key: const ValueKey('book-account-posting'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.bookAccountPosting),
          value: form.posting,
          onChanged: form.locked
              ? null
              : (v) {
                  form.posting = v;
                  refresh();
                },
        ),
        if (account != null && !form.locked)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('book-account-remove'),
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.bookAccountRemove),
              onPressed: () => _remove(context, ref, account, mappings),
            ),
          ),
      ],
    ),
  );
}

/// What the task holds besides its text fields.
class _AccountForm {
  _AccountForm({required BookAccount? account, required this.locked})
    : type = account?.type ?? AccountType.asset,
      posting = account?.isPosting ?? true;

  final bool locked;
  AccountType type;
  bool posting;
}

/// The problems of [draft], under their fields.
FieldErrors _problems(AppLocalizations l10n, BookAccount draft) => {
  for (final p in validateBookAccount(draft))
    switch (p) {
      BookAccountProblem.invalidCode => 'code',
      BookAccountProblem.nameMissing || BookAccountProblem.nameTooLong => 'name',
    }: switch (p) {
      BookAccountProblem.invalidCode => l10n.bookAccountCodeInvalid,
      BookAccountProblem.nameMissing => l10n.bookAccountNameRequired,
      BookAccountProblem.nameTooLong => l10n.bookAccountNameTooLong(bookAccountNameMax),
    },
};

/// Asks, then removes [account]; the task closes on a removal and says a refusal.
Future<void> _remove(BuildContext context, WidgetRef ref, BookAccount account, List<BookMapping> mappings) async {
  final l10n = context.l10n;
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.bookAccountRemoveTitle(account.code)),
      content: Text(l10n.bookAccountRemoveBody),
      actions: [
        TextButton(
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
  if (go != true || !context.mounted) return;
  final outcome = await ref.read(bookProfileCommandsProvider).removeAccount(account, mappings: mappings);
  if (!context.mounted) return;
  final words = bookSaveWords(l10n, outcome);
  if (words != null) {
    AppSnack.error(context, words);
    return;
  }
  ref.invalidate(bookChartProvider);
  AppSnack.success(context, l10n.bookAccountRemoved);
  Navigator.of(context).pop(true);
}
