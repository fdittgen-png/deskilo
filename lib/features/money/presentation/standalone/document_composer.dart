// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4405 -- what a quote and a standalone invoice share while they are written: one draft (the subject, two dates, the buyer's
// reference and order, optional notes, the lines) and one widget that shows it. What differs is data: the words, the keys of the
// date fields, the people to choose from and the dates proposed. A change to how a commercial document is composed is made once.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/adaptive/long_task_page.dart' show LongTaskStart;
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../domain/invoice_goods.dart';
import '../../domain/invoice_services.dart';
import '../../domain/line_unit.dart';
import '../../domain/standalone_invoice.dart';
import '../../domain/vat_rates_in_force.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider, businessNoVatProvider;
import '../../providers/line_unit_offer.dart';
import '../../providers/money_providers.dart' show vatRatesProvider;
import '../../providers/standalone_invoice_providers.dart' show invoiceGoodsItemsProvider, invoiceServicesProvider;
import '../screens/money_view_data.dart';
import '../widgets/service_sheet.dart' show ServiceEditor;
import 'document_customer_field.dart';
import 'document_terms_field.dart';
import 'line_facts.dart';
import 'line_pricing.dart';
import 'line_table.dart';
import 'numbered_lines.dart';
import 'rental_line_card.dart';
import 'standalone_line_editor.dart';
import 'standalone_line_form.dart';

/// What a commercial document holds while it is composed. The dates are what the person set: null until they do, so a screen
/// proposes its own default (the business's day, the payment term, the validity) and shows it.
class CommercialDocumentDraft {
  final reference = TextEditingController();
  final order = TextEditingController();
  final notes = TextEditingController();
  final List<StandaloneLineForm> lines = [StandaloneLineForm()];

  /// The customer the document is made out to.
  String? subject;

  /// The first date (the service date of an invoice, the issue date of a quote) and the last (the due date, the validity), as set.
  DateTime? startDate;
  DateTime? endDate;

  /// #4712 -- the payment-term profile the document names; null: the customer's.
  String? termsProfileId;

  /// #4996 -- the step of the line numbers of a quotation or an order (`numbered_lines.dart`); null: the lines carry none.
  int? numberStep;

  /// #4996 -- the lines the last insert or move renumbered to make room: each one's number before and after.
  List<({String from, String to})> renumbered = const [];

  /// Whether the lines showed days of their own: once they did they go on, so that no field leaves a day half typed.
  bool _daysShown = false;

  /// Whether each line shows its own day beside [ofDocument], the day of the whole document: none is set there, and a
  /// line has one.
  bool showsDays(DateTime? ofDocument) =>
      _daysShown = ofDocument == null && (_daysShown || lines.any((line) => line.requestedOn != null));

  /// How many rentals the last change of the customer took off the document (`rental_line_card.dart`).
  int rentalsTakenOff = 0;

  /// The first date as shown: the one set, else [today].
  DateTime startOn(DateTime today) => startDate ?? today;

  /// The last date as shown: the one set, else the one [proposed] for the first date shown (the payment term, the validity).
  DateTime endOn(DateTime today, DateTime Function(DateTime start) proposed) => endDate ?? proposed(startOn(today));

  /// What was typed in the reference, the order and the notes, trimmed.
  String get referenceText => reference.text.trim();
  String get orderText => order.text.trim();
  String get notesText => notes.text.trim();

  /// Gives the lines the identities the server kept for them, so the next save keeps them.
  void takeLineIds(List<StandaloneLine> saved) {
    // #4996 -- numbered lines come back in the order of their numbers: matched by number, not by position
    if (numberStep != null && takeLineIdsByNumber(lines, saved)) return;
    attachLineIds(lines, saved);
  }

  /// Replaces the lines with [from] (one empty line when there are none).
  void replaceLines(List<StandaloneLine> from) {
    for (final l in lines) {
      l.dispose();
    }
    _daysShown = false;
    lines
      ..clear()
      ..addAll([for (final line in from) StandaloneLineForm(from: line), if (from.isEmpty) StandaloneLineForm()]);
  }

  /// Takes line [index] out; a document always keeps one line to write in.
  void removeLine(int index) {
    lines.removeAt(index).dispose();
    if (lines.isEmpty) lines.add(StandaloneLineForm());
  }

  /// Gives every line [day], the document's own day wanted, as the server stores them while it is set; null changes
  /// none, so a day cleared later leaves each line the one it had.
  void giveLinesDay(DateTime? day) {
    if (day == null) return;
    for (final line in lines) {
      line.requestedOn = day;
    }
  }

  /// The lines as the composer sends them.
  List<StandaloneLine> toLines(BuildContext context) => [for (final l in lines) l.toLine(context)];

  void dispose() {
    reference.dispose();
    order.dispose();
    notes.dispose();
    for (final l in lines) {
      l.dispose();
    }
  }
}

/// The words and keys one document kind gives the composer.
class DocumentComposerWords {
  const DocumentComposerWords({
    required this.keyPrefix,
    required this.customerHint,
    required this.startLabel,
    required this.startKey,
    required this.endLabel,
    required this.endKey,
    required this.referenceLabel,
    this.orderLabel,
    this.notesLabel,
    this.noCustomers,
  });

  /// The prefix of the keys shared by both kinds (`<prefix>-customer`, `-reference`, `-order`, `-line-editor-<i>`, `-add-line`).
  final String keyPrefix;
  final String customerHint;
  final String startLabel;
  final String startKey;
  final String endLabel;
  final String endKey;
  final String referenceLabel;

  /// The buyer's order field's label, or null where the document is the order itself (#4623).
  final String? orderLabel;

  /// The notes field's label, or null where the document has no notes.
  final String? notesLabel;

  /// What to say instead of the customer field when there is nobody to choose or to add, or null for an empty field.
  final String? noCustomers;
}

/// The fields and the lines of a commercial document: the customer, two dates, the buyer's reference and order, the notes where the
/// document has them, and the line editors.
class DocumentComposer extends ConsumerWidget {
  const DocumentComposer({
    super.key,
    required this.workspaceId,
    required this.draft,
    required this.words,
    required this.startShown,
    required this.endShown,
    required this.locked,
    required this.onChanged,
    this.pieces = false,
    this.onReferenceChanged,
    this.customerLead,
    this.customerOverride,
    this.lineFacts,
    this.lineFields,
    this.lineDay,
    this.pricing,
    this.priceFacts,
    this.dateField,
    this.linesLead,
  });

  final String workspaceId;
  final CommercialDocumentDraft draft;
  final DocumentComposerWords words;

  /// The dates the fields show: what was set, else what the screen proposes; an end left empty is none (#4623, the day an order is wanted by).
  final DateTime startShown;
  final DateTime? endShown;
  final bool locked;

  /// Called after any edit: the screen rebuilds (and, for an invoice, drops its checked preview).
  final VoidCallback onChanged;

  /// Whether a goods line names the pieces it takes (an invoice does; a quote offers the item only).
  final bool pieces;

  /// Called when the reference or order is typed, for a screen that must know (an invoice's preview goes stale).
  final VoidCallback? onReferenceChanged;

  /// Shown above the customer, for a screen that offers another way to name it (an order's one-time customer switch).
  final Widget? customerLead;

  /// Shown in place of the customer picker, full width, for a customer entered on the document itself.
  final Widget? customerOverride;

  /// The facts the screen knows of each line (an order line's quote...), shown in the opened part of the line; null: none.
  final LineFactsOf<StandaloneLineForm>? lineFacts;

  /// The fields a screen adds to line [index] (where its goods go), shown in the opened part of the line; null: none.
  final Widget? Function(int index, StandaloneLineForm line)? lineFields;

  /// The day each line is wanted by: the day of the whole document, and the field of one line, which is a column of the
  /// table while the lines have days of their own; null where the document has none.
  final ({DateTime? ofDocument, Widget Function(int index, StandaloneLineForm line) field})? lineDay;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  /// Where the price of each line comes from, shown under the price; null where [lineFacts] says it.
  final LineFactsOf<StandaloneLineForm>? priceFacts;

  /// A third date of the document (the day a quote's customer wants the goods by), under the two it always has; null:
  /// none.
  final Widget? dateField;

  /// Shown above the lines, for what a screen offers to put on them (an invoice's open rentals); null: nothing.
  final Widget? linesLead;

  /// The VAT rates a line may pick: those in force, and a switched-off one a line already charges. A business that charges
  /// no VAT has none to pick, since the server would drop it.
  List<VatRate> _ratesOffered(WidgetRef ref) {
    final rates = (ref.watch(vatRatesProvider).value ?? const <VatRate>[]) // empty-ok: the rates only offer a choice; none leaves the business's default
        .inForceOr(draft.lines.map((line) => line.rateId));
    return ref.watch(businessChargesVatProvider) ? rates : const [];
  }

  /// Why the business charges no VAT, in its own legal wording where it has one; null when it charges it.
  String? _noVat(BuildContext context, WidgetRef ref) {
    final untaxed = ref.watch(businessNoVatProvider);
    if (untaxed == null) return null;
    if (untaxed.wording.isNotEmpty) return untaxed.wording;
    return untaxed.exempt ? context.l10n.documentNoVatExempt : context.l10n.documentNoVatNotSubject;
  }

  /// Opens the form of a new service and answers it as a line takes it; null when none was made, or one that is not on
  /// offer.
  Future<InvoiceService?> _newService(BuildContext context, WidgetRef ref) async {
    final id = await ServiceEditor.open(context, ref, workspaceId: workspaceId);
    if (id == null || !context.mounted) return null;
    final services = await ref.read(invoiceServicesProvider(workspaceId).future);
    return services.where((s) => s.id == id).firstOrNull;
  }

  /// Who the document is for: the shared customer field. A new document starts here.
  Widget _customerField() => LongTaskStart(
    active: draft.subject == null,
    child: DocumentCustomerField(
      keyPrefix: words.keyPrefix,
      workspaceId: workspaceId,
      value: draft.subject,
      hint: words.customerHint,
      noCustomers: words.noCustomers,
      locked: locked,
      // recorder-key-exempt: its own controls carry the keys of the prefix
      onChanged: (id) {
        draft
          ..takeRentalsOff(id)
          ..subject = id;
        onChanged();
      },
      onRecordChanged: onChanged,
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = words.keyPrefix;
    final rates = _ratesOffered(ref);
    final noVat = _noVat(context, ref);
    // #4433 -- with the goods ledger on, a line may sell an item kept in stock, and name its pieces where they are tagged
    final keys = ref.watch(enabledFeatureKeysProvider);
    final goods = featureOn(keys, 'stockManagement', byDefault: false)
        ? ref.watch(invoiceGoodsItemsProvider(workspaceId)).value ?? const <InvoiceGoodsItem>[] // empty-ok: the items only offer a choice; none leaves every line a service
        : const <InvoiceGoodsItem>[];
    // #4510 -- with the service catalogue on, a line may be picked from it
    final services = featureOn(keys, 'services', byDefault: true)
        ? ref.watch(invoiceServicesProvider(workspaceId)).value ?? const <InvoiceService>[] // empty-ok: the catalogue only offers a choice; none leaves every line free
        : const <InvoiceService>[];
    final makesServices = featureOn(keys, 'services', byDefault: true) && MoneyViewData.mayManageServices(ref);
    final namesPieces = pieces && featureOn(keys, 'stockTags', byDefault: false);
    final units = ref.watch(lineUnitOfferProvider((workspaceId: workspaceId, itemId: null, supplierId: null, use: LineUnitUse.sell, builtIn: const <LineUnit>[]))).units;
    final dated = lineDay != null && draft.showsDays(lineDay?.ofDocument);
    final typed = onReferenceChanged ?? () {};
    // #4712 -- the payment-term profiles the document may name
    final terms = documentTermsOffer(ref, workspaceId);
    final customer = _customerField();
    final payment = DocumentTermsField(
            key: ValueKey('$p-terms'),
            offer: terms,
            profileId: draft.termsProfileId,
            locked: locked,
            onChanged: (id) {
              draft.termsProfileId = id;
              onChanged();
            },
          );
    final reference = AppTextField(
          key: ValueKey('$p-reference'),
          controller: draft.reference,
          label: words.referenceLabel,
          enabled: !locked,
          onChanged: (_) => typed(),
        );
    final theme = Theme.of(context);
    Widget section(IconData icon, String title) => Row(children: [
      Icon(icon, color: theme.colorScheme.primary),
      const SizedBox(width: AppSpacing.sm),
      Expanded(child: Text(title, style: theme.textTheme.titleMedium?.strong)),
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card.outlined(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: AppSpacing.mdAll,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              section(Icons.business_outlined, l.invoicingColCustomer),
              const FormGap(),
              if (customerLead case final lead?) ...[lead, const FormGap.small()],
              // a customer entered on the document takes the whole width; its payment terms follow it
              if (customerOverride case final entered?) ...[
                entered,
                if (terms.isNotEmpty) ...[const FormGap(), payment],
              ] else if (terms.isEmpty)
                customer
              else
                FieldPair(first: customer, second: payment),
              const FormGap(),
              if (dateField case final field?)
                // three dates on one line where each is as wide as in a pair
                FieldPair(
                  labels: (words.endLabel, words.endLabel),
                  minRoom: FieldPairMetrics.pairMinWidth * 1.5 + AppSpacing.lg,
                  firstFlex: 2,
                  first: _dates(),
                  second: field,
                )
              else
                _dates(),
              const FormGap(),
              if (words.orderLabel case final orderLabel?)
                FieldPair(
                  first: reference,
                  second: AppTextField(
                    key: ValueKey('$p-order'),
                    controller: draft.order,
                    label: orderLabel,
                    enabled: !locked,
                    onChanged: (_) => typed(),
                  ),
                )
              else
                reference,
              if (words.notesLabel case final notes?) ...[
                const FormGap(),
                AppTextField(key: ValueKey('$p-notes'), controller: draft.notes, label: notes, enabled: !locked),
              ],
            ]),
          ),
        ),
        const FormGap.large(),
        section(Icons.format_list_numbered, l.standaloneInvoiceLines),
        const FormGap.small(),
        if (draft.rentalsTakenOff > 0) RentalsTakenOffNote(count: draft.rentalsTakenOff),
        ?linesLead,
        _tableHead(dated: dated, taxed: noVat == null && rates.isNotEmpty, noVat: noVat),
        for (final (i, line) in draft.lines.indexed)
          if (line.rental case final rental?)
            RentalLineCard(
              key: ValueKey('$p-line-rental-$i'),
              index: i,
              line: rental,
              enabled: !locked,
              onRemove: () {
                draft.removeLine(i);
                onChanged();
              },
            )
          else KeyedSubtree(key: line.asking.place, child: StandaloneLineEditor(
            key: ValueKey('$p-line-editor-$i'),
            index: i,
            form: line,
            rates: rates,
            goods: goods,
            services: services,
            onNewService: makesServices ? () => _newService(context, ref) : null,
            pieces: namesPieces,
            units: units,
            workspaceId: workspaceId,
            pricing: pricing,
            priceFacts: [...?lineFacts?.call(line), ...?priceFacts?.call(line)],
            factsKey: '$p-line-$i-facts',
            number: draft.numberStep == null ? null : (width, onEnter) => _number(i, width, onEnter),
            day: switch (lineDay) {
              final day? => KeyedSubtree(key: line.dayPlace, child: day.field(i, line)),
              null => null,
            },
            dated: dated,
            more: lineFields?.call(i, line),
            noVat: noVat,
            enabled: !locked,
            onChanged: onChanged,
            onRemove: draft.lines.length > 1
                ? () {
                    draft.removeLine(i);
                    onChanged();
                  }
                : null,
          )),
        const FormGap.small(),
        OutlinedButton.icon(
          key: ValueKey('$p-add-line'),
          onPressed: locked
              ? null
              : () {
                  draft.addLine();
                  onChanged();
                },
          icon: const Icon(Icons.add),
          label: Text(l.standaloneInvoiceAddLine),
        ),
        if (draft.numberStep != null) NumberedLinesFooter(key: ValueKey('$p-line-numbers'), keyPrefix: p, draft: draft, enabled: !locked, onChanged: onChanged),
      ],
    );
  }

  /// The headings above the lines where they are rows of a table, under the reason why the business charges no VAT;
  /// nothing where they are cards, which name their own fields.
  Widget _tableHead({required bool dated, required bool taxed, required String? noVat}) => LayoutBuilder(
    builder: (context, box) {
      final table = LineTable.of(context, box.maxWidth, numbered: draft.numberStep != null, dated: dated);
      if (!table.rows || draft.lines.every((line) => line.rental != null)) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.sm, children: [
          if (noVat != null) Text(context.l10n.standaloneNoVatCharged(noVat), key: ValueKey('${words.keyPrefix}-lines-no-vat')),
          LineTableHead(key: ValueKey('${words.keyPrefix}-lines-head'), table: table, taxed: taxed),
        ]),
      );
    },
  );

  /// The number of line [i] and its arrows, in a field [width] wide, for a quotation or an order.
  Widget _number(int i, double width, VoidCallback? onEnter) => LineNumberBar(
    key: ValueKey('${words.keyPrefix}-line-number-$i'),
    keyPrefix: words.keyPrefix,
    draft: draft,
    index: i,
    enabled: !locked,
    onChanged: onChanged,
    width: width,
    onEnter: onEnter,
  );

  /// The document's two dates, side by side.
  Widget _dates() => FieldPair(
    first: AppDateField(
      key: ValueKey(words.startKey),
      label: words.startLabel,
      value: startShown,
      enabled: !locked,
      onChanged: (d) {
        draft.startDate = d.date;
        onChanged();
      },
    ),
    second: AppDateField(
      key: ValueKey(words.endKey),
      label: words.endLabel,
      value: endShown,
      enabled: !locked,
      onChanged: (d) {
        draft.endDate = d.date;
        onChanged();
      },
    ),
  );
}
