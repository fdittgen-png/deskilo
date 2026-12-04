// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- Master data › Passes and memberships: what the business sells to pay for its sessions. Whoever
// manages the services adds a product, changes it (the next sale takes the change; what a person holds keeps the terms it
// was sold with), and archives one no longer sold. Nothing is deleted; every rule is the server's (1073, 1077).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/amount_input.dart' show readAmountInput;
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_category.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../money/providers/service_category_providers.dart'
    show serviceCategoriesProvider;
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../application/session_product_commands.dart';
import '../domain/session_products.dart';
import '../providers/session_product_providers.dart';

class SessionProductsScreen extends ConsumerWidget {
  const SessionProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionProductsTitle),
        actions: [
          HelpDot(
            l10n.sessionProductsTitle,
            anchor: HelpAnchor.sessionProducts,
          ),
        ],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('session-product-add'),
              onPressed: () => _Editor.open(
                context,
                ref,
                workspace.id,
                workspace.currencyCode,
                null,
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionProductAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.sessionProductsSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<SessionProduct>>.part(
                        value: ref.watch(sessionProductsProvider(workspace.id)),
                        onRetry: () => ref.invalidate(
                          sessionProductsProvider(workspace.id),
                        ),
                        data: (all) => _Products(
                          workspaceId: workspace.id,
                          currency: workspace.currencyCode,
                          all: all,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// What a refusal says.
String _refusalText(AppLocalizations l10n, SessionProductRefusal refusal) =>
    switch (refusal) {
      SessionProductRefusal.itemTaken => l10n.sessionProductItemTaken,
      SessionProductRefusal.moved => l10n.sessionProductMoved,
      SessionProductRefusal.failed => l10n.sessionSaveFailed,
    };

/// The words of a kind.
String sessionProductKindName(AppLocalizations l10n, SessionProductKind kind) =>
    switch (kind) {
      SessionProductKind.sessionPass => l10n.sessionProductKindPass,
      SessionProductKind.trial => l10n.sessionProductKindTrial,
      SessionProductKind.singleSession => l10n.sessionProductKindSingle,
      SessionProductKind.membership => l10n.sessionProductKindMembership,
    };

/// What a product gives, in one line: its sessions and days, or its quota.
String sessionProductTerms(AppLocalizations l10n, SessionProduct p) =>
    switch (p) {
      SessionProduct(
        kind: SessionProductKind.membership,
        quota: final q?,
        quotaPeriod: SessionQuotaPeriod.week,
      ) =>
        l10n.sessionProductTermsWeekly(q),
      SessionProduct(
        kind: SessionProductKind.membership,
        quota: final q?,
        quotaPeriod: SessionQuotaPeriod.month,
      ) =>
        l10n.sessionProductTermsMonthly(q),
      SessionProduct(kind: SessionProductKind.membership) =>
        l10n.sessionProductTermsUnlimited,
      _ => l10n.sessionProductTermsCounted(
        p.sessions ?? 0,
        p.validityDays ?? 0,
      ),
    };

/// What the page does: the sheet of a product, and the changes the cards make.
abstract final class _Editor {
  static void done(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    SessionProductRefusal? refusal,
  ) {
    ref.invalidate(sessionProductsProvider(workspaceId));
    if (refusal != null && context.mounted) {
      AppSnack.error(context, _refusalText(context.l10n, refusal));
    }
  }

  /// The sheet of a product: what it is, what it gives, what it covers, its price, and the till item it is sold as.
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    String currency,
    SessionProduct? product,
  ) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final commands = ref.read(sessionProductCommandsProvider);
    final cur = product?.currency ?? currency;
    final fields = FormControllers({
      'productName': product?.name ?? '',
      'productSessions': '${product?.sessions ?? 10}',
      'productValidity': '${product?.validityDays ?? 180}',
      'productQuota': '${product?.quota ?? 2}',
      'productPrice': product == null
          ? ''
          : amountInputText(
              product.priceMinor,
              currency: cur,
              locale: format.locale,
            ),
    });
    var kind = product?.kind ?? SessionProductKind.sessionPass;
    SessionQuotaPeriod? period = product?.quotaPeriod;
    final categories = {...?product?.categoryIds};
    String? item = product?.catalogueItemId;
    int? number(String key) => int.tryParse(fields.text(key).trim());
    AmountRead price() => readAmountInput(
      fields.text('productPrice'),
      locale: format.locale,
      currency: cur,
      allowNegative: false,
    );
    SessionProductDraft draft() => SessionProductDraft(
      kind: kind,
      name: fields.text('productName'),
      sessions: number('productSessions'),
      validityDays: number('productValidity'),
      quotaPeriod: period,
      quota: period == null ? null : number('productQuota'),
      categoryIds: categories,
      priceMinor: price().minor ?? -1,
      currency: cur,
      catalogueItemId: item,
    );
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: product == null
            ? l10n.sessionProductNew
            : l10n.sessionProductEdit,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('session-product-save'),
        onDispose: fields.dispose,
        validate: () {
          final problems = SessionProductRules.problems(draft());
          return {
            if (problems.contains(SessionProductProblem.name))
              'productName': l10n.sessionNameRequired,
            if (problems.contains(SessionProductProblem.sessions))
              'productSessions': l10n.sessionProductRange(
                '${SessionProductLimits.maxSessions}',
              ),
            if (problems.contains(SessionProductProblem.validity))
              'productValidity': l10n.sessionProductRange(
                '${SessionProductLimits.maxValidityDays}',
              ),
            if (problems.contains(SessionProductProblem.quota))
              'productQuota': l10n.sessionProductRange(
                '${SessionProductLimits.maxQuota}',
              ),
            if (price() case (minor: null, problem: final p))
              'productPrice': p == null
                  ? l10n.fieldProblemRequired
                  : amountInputProblemText(l10n, p, currency: cur),
          };
        },
        onSubmit: () async {
          final refusal = await commands.save(
            workspaceId,
            draft(),
            id: product?.id,
            expectedRevision: product?.revision,
          );
          ref.invalidate(sessionProductsProvider(workspaceId));
          return refusal == null || !context.mounted
              ? null
              : _refusalText(l10n, refusal);
        },
        builder: (context, refresh) => [
          AppChoiceChips<SessionProductKind>(
            key: const ValueKey('session-product-kind'),
            choices: [
              for (final k in SessionProductKind.values)
                AppChoice(
                  value: k,
                  label: sessionProductKindName(l10n, k),
                  key: ValueKey('session-product-kind-${k.wire}'),
                ),
            ],
            selected: kind,
            onSelected: (k) {
              kind = k;
              refresh();
            },
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('session-product-name'),
            controller: fields['productName'],
            fieldKey: 'productName',
            label: l10n.servicesName,
            maxLength: SessionProductLimits.nameMaxLength,
            autofocus: product == null,
          ),
          if (kind == SessionProductKind.sessionPass ||
              kind == SessionProductKind.trial)
            _number(fields, 'productSessions', l10n.sessionProductSessions),
          if (kind.counted)
            _number(fields, 'productValidity', l10n.sessionProductValidity),
          if (kind == SessionProductKind.membership) ...[
            Text(
              l10n.sessionProductQuotaLabel,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const FormGap.small(),
            AppChoiceChips<SessionQuotaPeriod?>(
              key: const ValueKey('session-product-quota'),
              choices: [
                AppChoice(
                  value: null,
                  label: l10n.sessionProductQuotaUnlimited,
                  key: const ValueKey('session-product-quota-none'),
                ),
                AppChoice(
                  value: SessionQuotaPeriod.week,
                  label: l10n.sessionProductQuotaWeek,
                  key: const ValueKey('session-product-quota-week'),
                ),
                AppChoice(
                  value: SessionQuotaPeriod.month,
                  label: l10n.sessionProductQuotaMonth,
                  key: const ValueKey('session-product-quota-month'),
                ),
              ],
              selected: period,
              onSelected: (p) {
                period = p;
                refresh();
              },
            ),
            const FormGap(),
            if (period != null)
              _number(fields, 'productQuota', l10n.sessionProductQuota),
          ],
          AppAmountField(
            key: const ValueKey('session-product-price'),
            controller: fields['productPrice'],
            fieldKey: 'productPrice',
            label: l10n.sessionProductPrice,
            currency: cur,
            allowNegative: false,
            isRequired: true,
          ),
          const FormGap(),
          Text(
            l10n.sessionProductCategories,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(
            l10n.sessionProductCategoriesHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const FormGap.small(),
          Consumer(
            builder: (context, ref, _) => AppFilterChips<String>(
              key: const ValueKey('session-product-categories'),
              choices: [
                for (final ServiceCategory c
                    in ref
                            .watch(serviceCategoriesProvider(workspaceId))
                            .value ??
                        const [])
                  AppChoice(
                    value: c.id,
                    label: c.label,
                    key: ValueKey('session-product-category-${c.id}'),
                  ),
              ],
              selected: categories,
              onToggled: (id) {
                if (!categories.remove(id)) categories.add(id);
                refresh();
              },
            ),
          ),
          const FormGap(),
          Consumer(
            builder: (context, ref, _) => AppDropdownField<String?>(
              key: const ValueKey('session-product-item'),
              label: l10n.sessionProductItem,
              value: item,
              items: [
                (null, l10n.sessionProductItemNone),
                for (final ServiceItem s
                    in ref.watch(allServicesProvider).value ?? const [])
                  if (s.active || s.id == item) (s.id, s.name),
              ],
              onChanged: (v) {
                item = v;
                refresh();
              },
            ),
          ),
        ],
      ),
    );
  }

  static Widget _number(FormControllers fields, String key, String label) =>
      AppTextField(
        key: ValueKey('session-product-$key'),
        controller: fields[key],
        fieldKey: key,
        label: label,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      );
}

class _Products extends ConsumerWidget {
  const _Products({
    required this.workspaceId,
    required this.currency,
    required this.all,
  });

  final String workspaceId;
  final String currency;
  final List<SessionProduct> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    if (all.isEmpty) {
      return Text(
        l10n.sessionProductsEmpty,
        key: const ValueKey('session-products-none'),
      );
    }
    Future<void> setActive(SessionProduct p, {required bool active}) async {
      final refusal = await ref
          .read(sessionProductCommandsProvider)
          .setActive(workspaceId, p, active: active);
      if (context.mounted) _Editor.done(context, ref, workspaceId, refusal);
    }

    String line(SessionProduct p) => l10n.sessionProductLine(
      sessionProductKindName(l10n, p.kind),
      sessionProductTerms(l10n, p),
      format.money(p.priceMinor, currency: p.currency),
    );
    Widget card(SessionProduct p) => Card(
      key: ValueKey('session-product-${p.id}'),
      child: ListTile(
        key: ValueKey('session-product-open-${p.id}'),
        title: Text(p.name),
        subtitle: Text(line(p)),
        onTap: p.active
            ? () => _Editor.open(context, ref, workspaceId, currency, p)
            : null,
        trailing: p.active
            ? IconButton(
                key: ValueKey('session-product-archive-${p.id}'),
                tooltip: l10n.sessionRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => setActive(p, active: false),
              )
            : TextButton(
                key: ValueKey('session-product-restore-${p.id}'),
                onPressed: () => setActive(p, active: true),
                child: Text(l10n.sessionRestore),
              ),
      ),
    );
    final archived = [
      for (final p in all)
        if (!p.active) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in all)
          if (p.active) card(p),
        if (archived.isNotEmpty) ...[
          const FormGap.large(),
          Text(
            l10n.sessionRetiredSection,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const FormGap.small(),
          for (final p in archived) card(p),
        ],
      ],
    );
  }
}
