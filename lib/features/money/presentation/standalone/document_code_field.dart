// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Scan or type a code" above the lines of a quote or an order: the server says what the code means for the document's
// customer, and the article goes on a line as if it had been picked by hand. A code that fits several articles is never
// guessed at, and an article the document has already is only shown.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_item_code.dart';
import '../../domain/invoice_goods.dart';
import '../../domain/line_unit.dart';
import '../../providers/customer_item_code_providers.dart';
import '../../providers/line_unit_offer.dart' show watchBusinessUnits;
import '../customer_codes/customer_code_text.dart';
import '../widgets/billing_party_link_texts.dart' show filmedName;
import 'commercial_document_draft.dart';
import 'goods_unit_field.dart' show GoodsLineWords, startGoodsLine;
import 'line_pricing.dart';
import 'line_unit_text.dart' show lineUnitName;
import 'numbered_lines.dart';
import 'standalone_line_form.dart';

/// The field for codes of the document [draft], for its customer [customerId]; without one it waits for the customer.
class DocumentCodeField extends ConsumerStatefulWidget {
  const DocumentCodeField({
    required this.keyPrefix,
    required this.workspaceId,
    required this.customerId,
    required this.draft,
    required this.goods,
    required this.locked,
    required this.onChanged,
    this.pricing,
    super.key,
  });

  final String keyPrefix;
  final String workspaceId;
  final String? customerId;
  final CommercialDocumentDraft draft;

  /// What a line can sell.
  final List<InvoiceGoodsItem> goods;
  final bool locked;

  /// Called after a line changed.
  final VoidCallback onChanged;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  @override
  ConsumerState<DocumentCodeField> createState() => _DocumentCodeFieldState();
}

class _DocumentCodeFieldState extends ConsumerState<DocumentCodeField> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  /// What the last code did, and whether it did nothing.
  ({String text, bool failed})? _said;

  /// The articles the last code fits, for the person to choose from.
  CustomerCodeAmbiguous? _choice;

  /// The codes one after the other: a reader is faster than the server.
  Future<void> _turn = Future.value();

  @override
  void didUpdateWidget(DocumentCodeField old) {
    super.didUpdateWidget(old);
    // what was said belongs to the customer before
    if (old.customerId != widget.customerId) {
      _said = null;
      _choice = null;
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Puts [code] in line behind those still being asked.
  void _submit(String code) {
    final typed = code.trim();
    if (typed.isEmpty) return;
    _inTurn(() => _ask(typed));
  }

  /// Does [work] once the codes before it are done. Work that fails says so and ends there: the codes behind it still have
  /// their turn.
  void _inTurn(Future<void> Function() work) => _turn = _turn.then(
    (_) => guardRead<void>(
      domain: 'money',
      message: 'a code on a document could not be taken',
      read: work,
      fallback: (_) {
        if (!mounted) return;
        setState(() => _said = null);
        // said over the page: the next code clears what the field says before anybody could read it
        AppSnack.error(context, context.l10n.customerCodeScanFailed);
      },
    ),
  );

  /// Asks what [typed] means for the customer the document has now, and does it.
  Future<void> _ask(String typed) async {
    final customer = widget.customerId;
    if (!mounted || widget.locked || customer == null) return;
    final l10n = context.l10n;
    final port = ref.read(customerItemCodesPortProvider);
    setState(() {
      _said = null;
      _choice = null;
    });
    Object? failure;
    final meaning = await guardRead<CodeMeaning?>(
      domain: 'money',
      message: 'a code on a document could not be looked up',
      read: () => port.resolve(widget.workspaceId, customer, typed),
      fallback: (e) {
        failure = e;
        return null;
      },
    );
    // the document went to another customer, or was sent, while the server answered
    if (!mounted || widget.locked || widget.customerId != customer) return;
    if (failure case final CustomerCodeAmbiguous fits) {
      setState(() => _choice = fits);
    } else if (failure != null) {
      _say(l10n.customerCodeScanFailed, failed: true);
    } else if (meaning != null) {
      await _take(l10n, meaning, typed);
    }
  }

  /// Shows [text] under the field; what [failed] keeps what was typed.
  void _say(String text, {bool failed = false}) => setState(() => _said = (text: text, failed: failed));

  /// Empties the field, unless something else was typed since [typed].
  void _taken(String typed) {
    if (_code.text.trim() == typed) _code.clear();
  }

  /// Puts the article of [meaning] on a line, or says why not.
  Future<void> _take(AppLocalizations l10n, CodeMeaning meaning, String typed) async {
    final article = meaning.article;
    if (article == null) return _say(l10n.customerCodeScanUnknown(typed), failed: true);
    final item = widget.goods.where((g) => g.id == article.id).firstOrNull;
    if (item == null) return _say(l10n.customerCodeScanNotSold(article.name), failed: true);
    final variant = meaning.variant;
    final name = [item.name, ?variant?.label].join(' · ');
    final unit = meaning.unit ?? article.unit ?? item.unit;
    final lines = widget.draft.lines;
    final there = lines.where((line) => _sells(line, item.id, variant?.id, unit)).firstOrNull;
    if (there != null) {
      _taken(typed);
      return _show(l10n, there, name);
    }
    var line = lines.where((l) => l.isUntouched).firstOrNull;
    if (line == null) {
      widget.draft.addLine();
      line = lines.last;
    }
    line
      ..sell(item)
      ..variantId = variant?.id
      ..quantityField.text = '1';
    _taken(typed);
    final matched = _matchText(l10n, meaning.matchedBy);
    _say(matched == null ? name : l10n.customerCodeScanTaken(name, matched));
    widget.onChanged();
    final GoodsLineWords words = (
      workspaceId: widget.workspaceId,
      locale: appFormatOf(context).locale,
      labelOf: (LineUnit u) => lineUnitName(l10n, code: u.code, label: u.label),
      pricing: widget.pricing,
    );
    await startGoodsLine(ProviderScope.containerOf(context, listen: false), line, item.id, words, unit: unit, done: () {
      if (mounted) widget.onChanged();
    });
  }

  /// Whether [line] sells the article [item] in [unit]; a code of the article alone fits a line of any of its variants.
  static bool _sells(StandaloneLineForm line, String item, String? variant, String unit) =>
      line.rental == null &&
      line.itemId == item &&
      (variant == null || line.variantId == variant) &&
      line.goodsUnit?.code == unit;

  /// Brings [line] into view and says that it has [name] already. The field keeps the cursor, so that the next code is not
  /// read into the line.
  void _show(AppLocalizations l10n, StandaloneLineForm line, String name) {
    final number = line.lineNo.text.trim();
    final at = number.isEmpty ? '${widget.draft.lines.indexOf(line) + 1}' : number;
    if (line.asking.place.currentContext case final place?) unawaited(Scrollable.ensureVisible(place));
    // said over the page: the field may have left the screen
    AppSnack.info(context, l10n.customerCodeScanAlready(name, at));
  }

  /// What matched, in words; null when the answer does not say.
  String? _matchText(AppLocalizations l10n, CodeMatch? match) => switch (match) {
    null => null,
    CodeMatch.customerCode => switch (_customerName()) {
      '' => l10n.customerCodeMatchCustomerUnnamed,
      final name => l10n.customerCodeMatchCustomer(name),
    },
    _ when match.isTag => l10n.customerCodeMatchTag,
    _ => l10n.customerCodeMatchOwn,
  };

  /// The customer's name as its codes were read with; empty while they are not.
  String _customerName() {
    final key = (workspaceId: widget.workspaceId, customerId: widget.customerId, itemId: null);
    final code = ref.read(customerItemCodesProvider(key)).value?.firstOrNull; // the name of the customer asked for: a stale list has the same
    return code == null || code.customerName.isEmpty ? '' : filmedName(ref, code.customerId, code.customerName);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final waits = widget.customerId == null;
    final usable = !waits && !widget.locked;
    final said = _said;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (usable) ?ref.watch(documentCodeScannerProvider)?.call(_submit),
          AppTextField(
            key: ValueKey('${widget.keyPrefix}-code'),
            controller: _code,
            focusNode: _focus,
            label: l10n.customerCodeScanField,
            helper: waits ? l10n.customerCodeScanCustomerFirst : null,
            error: said != null && said.failed ? said.text : null,
            enabled: usable,
            textInputAction: TextInputAction.done,
            onSubmitted: (code) {
              // a reader types the next code into the same field
              _focus.requestFocus();
              _submit(code);
            },
          ),
          if (said != null && !said.failed)
            Semantics(liveRegion: true, child: Text(said.text, key: ValueKey('${widget.keyPrefix}-code-said'))),
          if (_choice case final fits? when usable) ..._articles(l10n, fits),
        ],
      ),
    );
  }

  /// The articles a code fits, each a button.
  List<Widget> _articles(AppLocalizations l10n, CustomerCodeAmbiguous fits) {
    final units = watchBusinessUnits(ref, widget.workspaceId);
    return [
      Semantics(liveRegion: true, child: Text(l10n.customerCodeScanTwo(fits.code), key: ValueKey('${widget.keyPrefix}-code-two'))),
      const FormGap.small(),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final (i, fit) in fits.articles.indexed)
            OutlinedButton(
              key: ValueKey('${widget.keyPrefix}-code-choice-$i'),
              onPressed: () {
                setState(() => _choice = null);
                final chosen = CodeMeaning(code: fits.code, article: fit.article, variant: fit.variant, unit: fit.unit);
                _inTurn(() async {
                  if (mounted) await _take(l10n, chosen, fits.code);
                });
              },
              child: Text([
                fit.article.name,
                ?fit.variant?.label,
                if (fit.unit case final unit?) customerCodeUnitText(l10n, units, unit),
              ].join(' · ')),
            ),
        ],
      ),
    ];
  }
}
