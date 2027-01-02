// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3308 — guest passes at the desk: the passes the space sells, and the
// sale of one to a guest who is not a member. The guest is typed in THE
// identity form (PersonalInfoForm), the pass in its extra section, and
// one Save sells: the server books the place, charges and invoices the
// pass, and records the payment when the money was taken.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/shortcuts/app_shortcuts.dart';
import '../../../../core/shortcuts/shortcut_scope.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_calendar.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart' show serverAnswered;
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/domain/personal_info.dart';
import '../../../profile/presentation/widgets/personal_info_form.dart';
import '../../application/refused_invoice.dart';
import '../../domain/guest_pass.dart';
import '../../providers/guest_pass_providers.dart';
import '../../providers/guest_pass_taken_seam.dart';
import '../widgets/guest_pass_records.dart';
import '../widgets/guest_pass_sale_section.dart';
import '../widgets/refused_invoice_notice.dart';

/// The most of the page the offers take above the passes sold.
const double _offersShare = 0.45;

class GuestPassesScreen extends ConsumerStatefulWidget {
  const GuestPassesScreen({super.key});

  @override
  ConsumerState<GuestPassesScreen> createState() => _GuestPassesScreenState();
}

class _GuestPassesScreenState extends ConsumerState<GuestPassesScreen> {
  GuestPassDraft? _draft;
  String _requestId = newRequestId();
  bool _saving = false;

  /// What the invoice of the last sale was refused for; empty while nothing was.
  final _lacking = ValueNotifier<List<String>>(const []);

  @override
  void dispose() {
    _lacking.dispose();
    super.dispose();
  }

  /// The draft a sale starts with: the first pass on offer, today from nine to six.
  GuestPassDraft _fresh(List<GuestPassOffer> offers) {
    final now = ref.read(clockProvider).now();
    return GuestPassDraft(
      offer: offers.where((o) => o.active).firstOrNull,
      seatId: null,
      // #5237 -- the space's own today, not the device's.
      day: businessDayOf(ref.read(businessCalendarProvider), now),
      startMinutes: 9 * 60,
      endMinutes: 18 * 60,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: pageBar(context, title: l10n.guestPassesTitle),
      body: workspace == null
          ? const LoadingView()
          : _body(l10n, workspace),
    );
  }

  Widget _body(AppLocalizations l10n, Workspace workspace) {
    final offers = ref.watch(guestPassOffersProvider(workspace.id));
    final held = {for (final p in ref.watch(myPermissionsProvider)) p.wireName};
    final currency = appFormatOf(context).moneyIn(workspace.currencyCode);
    final list = offers.value;
    if (list == null) return const LoadingView();
    final draft = _draft;
    if (draft != null) return _sale(l10n, workspace, list, draft, currency);
    // #3614 — who may read the sales sees them as records under the offers.
    final readsSales =
        held.contains('viewFinances') || held.contains('issueInvoices');
    final manages = held.contains('manageServices');
    Widget edit(GuestPassOffer o) => IconButton(
      key: ValueKey('guest-pass-edit-${o.id}'),
      tooltip: l10n.guestPassEdit,
      icon: const Icon(Icons.edit_outlined),
      onPressed: () => _editOffer(workspace, currency, o),
    );
    // #4795 -- the offers are a records table (cards on a phone): a row opens its edit for who manages them.
    final offersPart = Padding(
      key: const ValueKey('guest-passes'),
      padding: AppSpacing.gutterAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // #3614 — words in a reading measure, beside the full-width table.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
              child: Text(l10n.guestPassesIntro),
            ),
          ),
          const FormGap(),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (manages)
                OutlinedButton.icon(
                  key: const ValueKey('guest-pass-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.guestPassAdd),
                  onPressed: () => _editOffer(workspace, currency, null),
                ),
              if (held.contains('issueInvoices') && list.any((o) => o.active))
                FilledButton.icon(
                  key: const ValueKey('guest-pass-sell'),
                  icon: const Icon(Icons.confirmation_number_outlined),
                  label: Text(l10n.guestPassSell),
                  onPressed: () => _startSale(list),
                ),
            ],
          ),
          const FormGap(),
          Expanded(
            child: RecordsTable<GuestPassOffer>(
              tableId: 'guest-pass-offers',
              rows: list,
              keyOf: (o) => o.id,
              searchText: (o) => o.name,
              onOpen: (o) async {
                if (manages) await _editOffer(workspace, currency, o);
              },
              empty: Text(l10n.guestPassesEmpty),
              columns: [
                RecordColumn(
                  id: 'name',
                  label: l10n.guestPassName,
                  flex: 3,
                  hideable: false,
                  sortKey: (o) => o.name,
                  cell: (_, o) => Text(
                    o.name,
                    key: ValueKey('guest-pass-offer-${o.id}'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                RecordColumn(
                  id: 'price',
                  label: l10n.guestPassPrice,
                  kind: RecordColumnKind.number,
                  rank: 0,
                  flex: 2,
                  sortKey: (o) => o.priceCents,
                  cell: (_, o) => Text(_price(l10n, o, currency)),
                ),
              ],
              cardBuilder: (_, o) => ListTile(
                key: ValueKey('guest-pass-offer-${o.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(o.name),
                subtitle: Text(_price(l10n, o, currency)),
                trailing: manages ? edit(o) : null,
              ),
            ),
          ),
        ],
      ),
    );
    if (!readsSales) return offersPart;
    return ShortcutScope(
      // #3614 — N: sell a pass.
      handlers: {
        if (held.contains('issueInvoices') && list.any((o) => o.active))
          AppShortcutId.newRecord: () => _startSale(list),
      },
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The offers take at most this share of the page; the passes
            // sold the rest.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: box.maxHeight * _offersShare,
              ),
              child: offersPart,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
              ),
              child: Text(
                l10n.guestPassesSoldTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: GuestPassRecords(
                workspaceId: workspace.id,
                offers: list,
                currency: currency,
                canRevoke: held.contains('issueInvoices'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the form of a new sale.
  void _startSale(List<GuestPassOffer> offers) => setState(() {
    _draft = _fresh(offers);
    _requestId = newRequestId();
    _lacking.value = const [];
  });

  /// The sale of one pass: the guest in the identity form, the pass in its extra section.
  Widget _sale(
    AppLocalizations l10n,
    Workspace workspace,
    List<GuestPassOffer> offers,
    GuestPassDraft draft,
    MoneyFormat currency,
  ) {
    // #3680 — the places a pass is sold for, as read.
    final placesRead = ref.watch(guestPassPlacesProvider(workspace.id));
    final placesStandIn = ReadsAnswer.of([placesRead]).standIn(
      onRetry: () => ref.invalidate(guestPassPlacesProvider(workspace.id)),
    );
    if (placesStandIn != null) return placesStandIn;
    final places = placesRead.requireValue;
    final form = PersonalInfoForm(
      key: ValueKey('guest-pass-form-$_requestId'),
      managed: true,
      initial: PersonalInfo.empty,
      workspaceCountry: workspace.countryCode,
      saving: _saving,
      intro: l10n.guestPassSaleIntro,
      layout: PersonalInfoLayout.paired,
      extraSection: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GuestPassSaleSection(
            key: const ValueKey('guest-pass-section'),
            draft: draft,
            offers: offers,
            places: places,
            currency: currency,
            onChanged: (d) => setState(() => _draft = d),
          ),
          // right above the button that was pressed
          ValueListenableBuilder(
            valueListenable: _lacking,
            builder: (_, missing, _) =>
                RefusedInvoiceNotice(missing: missing, onFilled: () => _lacking.value = const []),
          ),
        ],
      ),
      onSave: (info) => _sell(workspace, info, currency, (offers: offers, places: places)),
    );
    // the page is as wide as the passes sold need; the form in it keeps the column of a form, and scrolls
    return SingleChildScrollView(padding: AppSpacing.gutterAll, child: FormColumn(child: form));
  }

  /// Sells the pass of the draft to the guest in [info], checked against what was read when the form opened.
  Future<void> _sell(
    Workspace workspace,
    PersonalInfo info,
    MoneyFormat currency,
    ({List<GuestPassOffer> offers, List<GuestPassPlace> places}) read,
  ) async {
    final l10n = context.l10n;
    final draft = _draft;
    if (draft == null) return;
    // #5237 -- every day inside the space's window, the offer and the place
    // still those read: the same rules the form shows.
    final window = guestPassWindowOf(ref, listen: false);
    final problems = guestPassProblems(
      draft,
      window: window,
      offers: read.offers,
      places: read.places,
      taken: switch (draft.time) {
        final time? =>
          ref.read(guestPassTakenSeatsProvider(time)).settled ?? const {}, // empty-ok: not read, the server refuses a taken place
        null => const {},
      },
    );
    if (problems.isNotEmpty) {
      AppSnack.error(context, guestPassProblemText(context, problems.first, window));
      return;
    }
    final guest = info.normalized();
    if (guest.personName.isEmpty) {
      AppSnack.error(context, l10n.guestPassNameRequired);
      return;
    }
    setState(() => _saving = true);
    _lacking.value = const [];
    GuestPassSale? sale;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'guest pass sale failed',
      requestId: _requestId,
      errorText: l10n.guestPassSaleFailed,
      action: () async {
        try {
          sale = await ref.read(guestPassCommandsProvider).sell(
                workspace.id,
                draft: draft,
                guest: guest.toDb(),
                requestId: _requestId,
              );
        } on Object catch (error, st) {
          if (!mounted) rethrow;
          // refused: somebody may have taken the place since it was read
          if (serverAnswered(error)) ref.invalidate(guestPassTakenSeatsProvider);
          final missing = invoiceFactsMissingIn(error);
          if (missing.isEmpty) rethrow;
          // the place and the hours are fine: the form itself says what the invoice lacks
          TraceLogger.instance.warn('money', 'guest pass not sold: its invoice lacks facts', error: error, stackTrace: st);
          _lacking.value = missing;
        }
      },
    );
    if (!mounted) return;
    setState(() => _saving = false);
    final done = sale;
    if (!ok || done == null) return;
    AppSnack.success(
      context,
      l10n.guestPassSold(currency.formatMinor(done.amountCents), guest.personName),
    );
    setState(() => _draft = null);
  }

  Future<void> _editOffer(
    Workspace workspace,
    MoneyFormat currency,
    GuestPassOffer? offer,
  ) async {
    final l10n = context.l10n;
    final fields = FormControllers({
      'name': offer?.name ?? '',
      'price': offer == null ? '' : centsToMajor(offer.priceCents),
    });
    var unit = offer?.unit ?? GuestPassUnit.day;
    var active = offer?.active ?? true;
    // #4943 -- the member's format, read when the sheet opens.
    final format = appFormatOf(context);
    FieldErrors check() {
      final problems = guestPassOfferProblems(
        fields['name'].text,
        format.parseMinor(fields['price'].text),
      );
      return {
        if (problems.contains(GuestPassOfferProblem.name))
          'name': l10n.guestPassNameRequired,
        if (problems.contains(GuestPassOfferProblem.price))
          'price': l10n.guestPassPriceInvalid,
      };
    }

    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: offer == null ? l10n.guestPassAdd : l10n.guestPassEdit,
        submitLabel: l10n.commonSave,
        submitKey: const ValueKey('guest-pass-offer-save'),
        onDispose: fields.dispose,
        validate: check,
        onSubmit: () async {
          final ok = await runGuarded(
            ref.context,
            domain: 'money',
            message: 'guest pass save failed',
            errorText: l10n.guestPassSaveFailed,
            action: () => ref.read(guestPassCommandsProvider).saveOffer(
                  workspace.id,
                  id: offer?.id,
                  name: fields['name'].text.trim(),
                  unit: unit,
                  priceCents: format.parseMinor(fields['price'].text)!,
                  vatRateId: offer?.vatRateId,
                  active: active,
                ),
          );
          if (!ok) return l10n.guestPassSaveFailed;
          unawaited(savedTo(ref, const ['guest_pass_offers']));
          return null;
        },
        builder: (context, refresh) => [
          AppTextField(
            controller: fields['name'],
            fieldKey: 'name',
            label: l10n.guestPassName,
          ),
          const FormGap(),
          AppChoiceChips<GuestPassUnit>(
            key: const ValueKey('guest-pass-unit'),
            choices: [
              AppChoice(
                value: GuestPassUnit.day,
                label: l10n.guestPassUnitDay,
                key: const ValueKey('guest-pass-unit-day'),
              ),
              AppChoice(
                value: GuestPassUnit.hour,
                label: l10n.guestPassUnitHour,
                key: const ValueKey('guest-pass-unit-hour'),
              ),
            ],
            selected: unit,
            onSelected: (u) {
              unit = u;
              refresh();
            },
          ),
          const FormGap(),
          AppTextField(
            controller: fields['price'],
            fieldKey: 'price',
            label: l10n.guestPassPrice,
            suffixText: workspace.currencyCode,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          AppSwitchRow(
            key: const ValueKey('guest-pass-active'),
            title: l10n.guestPassActive,
            value: active,
            onChanged: (v) {
              active = v;
              refresh();
            },
          ),
        ],
      ),
    );
  }

  String _price(AppLocalizations l10n, GuestPassOffer o, MoneyFormat currency) {
    final p = currency.formatMinor(o.priceCents);
    return o.unit == GuestPassUnit.hour
        ? l10n.guestPassPerHour(p)
        : l10n.guestPassPerDay(p);
  }
}
