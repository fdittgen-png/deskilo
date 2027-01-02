// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the sheet of a session product: what it is, what it gives (its sessions and days, or a
// membership's quota), its price, the service categories it covers and the till item it is sold as. It checks the table's
// rules before it saves (SessionProductRules); the server checks them again.
//
// The kind stands first and brings its own start: a pass follows the business's own pass, a trial and a single session are
// one session for a month, a membership has no numbers and takes the quota of the first active one that has it. Another
// kind changes only the numbers nobody typed. The price says that VAT is inside, with the amount without it below.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/amount_input.dart' show readAmountInput;
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_category.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../money/providers/service_category_providers.dart' show serviceCategoriesProvider;
import '../domain/session_products.dart';
import '../providers/session_product_providers.dart';
import '../providers/session_product_vat_providers.dart';
import 'session_product_words.dart';
import 'session_refused_text.dart';

/// The sheet of a product.
abstract final class SessionProductSheet {
  /// Opens the sheet of [product] (a new one when null) of [workspaceId], priced in [currency] when new.
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    String currency,
    SessionProduct? product,
  ) async {
    final l10n = context.l10n;
    final commands = ref.read(sessionProductCommandsProvider);
    final form = _ProductForm(
      product,
      currency: product?.currency ?? currency,
      locale: appFormatOf(context).locale,
      like: SessionProductRules.like(ref.read(sessionProductsProvider(workspaceId)).settled ?? const []), // empty-ok: unread, the fields start empty and the sheet asks
    );
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: product == null ? l10n.sessionProductNew : l10n.sessionProductEdit,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('session-product-save'),
        onDispose: form.fields.dispose,
        validate: () => form.problems(l10n),
        onSubmit: () async {
          final refusal = await commands.save(workspaceId, form.draft(), id: product?.id, expectedRevision: product?.revision);
          ref.invalidate(sessionProductsProvider(workspaceId));
          return refusal == null || !context.mounted ? null : sessionProductRefusalText(l10n, refusal);
        },
        builder: (context, refresh) => form.build(context, workspaceId, refresh),
      ),
    );
  }
}

/// What the sheet holds while it is open.
class _ProductForm {
  /// A form on [product], or on a new pass in [currency] started from [like].
  _ProductForm(SessionProduct? product, {required String currency, required String locale, required SessionProductLike like})
    : this._(
        product,
        currency: currency,
        locale: locale,
        like: like,
        start: SessionProductRules.startOf(SessionProductKind.sessionPass, like),
      );

  _ProductForm._(
    SessionProduct? product, {
    required this.currency,
    required this.locale,
    required this.like,
    required SessionProductStart start,
  }) : kind = product?.kind ?? SessionProductKind.sessionPass,
      // what a saved product says counts as typed: another kind keeps it
      _typed = {
        if (product?.sessions != null) SessionProductNumber.sessions,
        if (product?.validityDays != null) SessionProductNumber.validityDays,
      },
      period = product?.quotaPeriod,
      categories = {...?product?.categoryIds},
      item = product?.catalogueItemId,
      fields = FormControllers({
        'productName': product?.name ?? '',
        'productSessions': '${(product == null ? start.sessions : product.sessions) ?? ''}',
        'productValidity': '${(product == null ? start.validityDays : product.validityDays) ?? ''}',
        'productQuota': '${product?.quota ?? like.quota ?? ''}',
        'productPrice': product == null ? '' : amountInputText(product.priceMinor, currency: product.currency, locale: locale),
      });

  final String currency;
  final String locale;
  final SessionProductLike like;
  final FormControllers fields;

  /// The numbers the person typed: another kind leaves them alone.
  final Set<SessionProductNumber> _typed;
  SessionProductKind kind;
  SessionQuotaPeriod? period;
  final Set<String> categories;
  String? item;

  int? _number(String key) => int.tryParse(fields.text(key).trim());

  AmountRead _price() => readAmountInput(fields.text('productPrice'), locale: locale, currency: currency, allowNegative: false);

  SessionProductDraft draft() => SessionProductDraft(
    kind: kind,
    name: fields.text('productName'),
    sessions: _number('productSessions'),
    validityDays: _number('productValidity'),
    quotaPeriod: period,
    quota: period == null ? null : _number('productQuota'),
    categoryIds: categories,
    priceMinor: _price().minor ?? -1,
    currency: currency,
    catalogueItemId: item,
  );

  FieldErrors problems(AppLocalizations l10n) {
    final found = SessionProductRules.problems(draft());
    String range(int max) => l10n.sessionProductRange('$max');
    return {
      if (found.contains(SessionProductProblem.name)) 'productName': l10n.sessionNameRequired,
      if (found.contains(SessionProductProblem.sessions)) 'productSessions': range(SessionProductLimits.maxSessions),
      if (found.contains(SessionProductProblem.validity)) 'productValidity': range(SessionProductLimits.maxValidityDays),
      if (found.contains(SessionProductProblem.quota)) 'productQuota': range(SessionProductLimits.maxQuota),
      if (_price() case (minor: null, problem: final p))
        'productPrice': p == null ? l10n.fieldProblemRequired : amountInputProblemText(l10n, p, currency: currency),
    };
  }

  List<Widget> build(BuildContext context, String workspaceId, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      _kindChips(l10n, refresh),
      const FormGap(),
      AppTextField(
        key: const ValueKey('session-product-name'),
        controller: fields['productName'],
        fieldKey: 'productName',
        label: l10n.servicesName,
        maxLength: SessionProductLimits.nameMaxLength,
      ),
      if (kind == SessionProductKind.sessionPass || kind == SessionProductKind.trial)
        FieldPair(
          labels: (l10n.sessionProductSessions, l10n.sessionProductValidity),
          first: _numberField('productSessions', l10n.sessionProductSessions),
          second: _numberField('productValidity', l10n.sessionProductValidity),
        )
      else if (kind.counted)
        _numberField('productValidity', l10n.sessionProductValidity),
      if (kind == SessionProductKind.membership) ..._quota(context, refresh),
      _priceField(context, refresh),
      const FormGap(),
      ..._categories(context, workspaceId, refresh),
      const FormGap(),
      _item(l10n, refresh),
    ];
  }

  /// The price, its VAT inside named in the label and the amount without it below; a business that charges no VAT, or a
  /// rate of zero, reads the price alone. A membership's price is read again below as it is asked: a month.
  Widget _priceField(BuildContext context, VoidCallback refresh) => Consumer(
    builder: (context, ref, _) {
      final l10n = context.l10n;
      final format = appFormatOf(context);
      final vat = ref.watch(sessionProductVatProvider);
      final percent = vat.percentOf(item);
      final gross = _price().minor;
      final field = AppAmountField(
        key: const ValueKey('session-product-price'),
        controller: fields['productPrice'],
        fieldKey: 'productPrice',
        label: switch (percent) {
          _ when !vat.charged => l10n.servicesPrice,
          null => l10n.sessionProductPriceVatAny,
          0 => l10n.servicesPrice,
          final rate => l10n.sessionProductPriceVat(format.ratePercent(rate)),
        },
        helper: percent == null || percent == 0 || gross == null
            ? null
            : l10n.sessionProductPriceNet(format.money(SessionProductVat.netOf(gross, percent), currency: currency)),
        currency: currency,
        allowNegative: false,
        isRequired: true,
        onChanged: (_) => refresh(),
      );
      if (kind != SessionProductKind.membership || gross == null || gross == 0) return field;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field,
          Text(
            l10n.sessionSubscriptionPrice(format.money(gross, currency: currency)),
            key: const ValueKey('session-product-price-month'),
          ),
        ],
      );
    },
  );

  /// Makes the product a [next]: the numbers nobody typed take that kind's own start.
  void _changeKind(SessionProductKind next) {
    kind = next;
    final numbers = SessionProductRules.restart(
      next,
      like,
      shown: (sessions: _number('productSessions'), validityDays: _number('productValidity')),
      typed: _typed,
    );
    if (!_typed.contains(SessionProductNumber.sessions)) fields['productSessions'].text = '${numbers.sessions ?? ''}';
    if (!_typed.contains(SessionProductNumber.validityDays)) {
      fields['productValidity'].text = '${numbers.validityDays ?? ''}';
    }
  }

  Widget _kindChips(AppLocalizations l10n, VoidCallback refresh) => AppChoiceChips<SessionProductKind>(
    key: const ValueKey('session-product-kind'),
    choices: [
      for (final k in SessionProductKind.values)
        AppChoice(value: k, label: sessionProductKindName(l10n, k), key: ValueKey('session-product-kind-${k.wire}')),
    ],
    selected: kind,
    onSelected: (k) {
      _changeKind(k);
      refresh();
    },
  );

  Widget _numberField(String key, String label) => AppTextField(
    key: ValueKey('session-product-$key'),
    controller: fields[key],
    fieldKey: key,
    label: label,
    onChanged: (_) => switch (key) {
      'productSessions' => _typed.add(SessionProductNumber.sessions),
      'productValidity' => _typed.add(SessionProductNumber.validityDays),
      _ => null,
    },
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
  );

  List<Widget> _quota(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      Text(l10n.sessionProductQuotaLabel, style: Theme.of(context).textTheme.titleSmall),
      const FormGap.small(),
      AppChoiceChips<SessionQuotaPeriod?>(
        key: const ValueKey('session-product-quota'),
        choices: [
          AppChoice(value: null, label: l10n.sessionProductQuotaUnlimited, key: const ValueKey('session-product-quota-none')),
          AppChoice(value: SessionQuotaPeriod.week, label: l10n.sessionProductQuotaWeek, key: const ValueKey('session-product-quota-week')),
          AppChoice(value: SessionQuotaPeriod.month, label: l10n.sessionProductQuotaMonth, key: const ValueKey('session-product-quota-month')),
        ],
        selected: period,
        onSelected: (p) {
          period = p;
          refresh();
        },
      ),
      const FormGap(),
      if (period != null) _numberField('productQuota', l10n.sessionProductQuota),
    ];
  }

  List<Widget> _categories(BuildContext context, String workspaceId, VoidCallback refresh) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return [
      Text(l10n.sessionProductCategories, style: text.titleSmall),
      Text(l10n.sessionProductCategoriesHint, style: text.bodySmall),
      const FormGap.small(),
      Consumer(
        builder: (context, ref, _) {
          // a picker offers nothing while its list loads; the product's own categories are kept as they are
          final read = ref.watch(serviceCategoriesProvider(workspaceId));
          final List<ServiceCategory> all = read.value ?? const []; // empty-ok: loading picker
          return AppFilterChips<String>(
            key: const ValueKey('session-product-categories'),
            choices: [
              for (final c in all)
                AppChoice(value: c.id, label: c.label, key: ValueKey('session-product-category-${c.id}')),
            ],
            selected: categories,
            onToggled: (id) {
              if (!categories.remove(id)) categories.add(id);
              refresh();
            },
          );
        },
      ),
    ];
  }

  Widget _item(AppLocalizations l10n, VoidCallback refresh) => Consumer(
    builder: (context, ref, _) => AppDropdownField<String?>(
      key: const ValueKey('session-product-item'),
      label: l10n.sessionProductItem,
      value: item,
      items: [
        (null, l10n.sessionProductItemNone),
        // a picker offers nothing while its list loads; the product's own item is kept as it is
        for (final ServiceItem s in ref.watch(allServicesProvider).value ?? const []) // empty-ok: loading picker
          if (s.active || s.id == item) (s.id, s.name),
      ],
      onChanged: (v) {
        item = v;
        refresh();
      },
    ),
  );
}
