// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a supplier's bill holds of its lines: the entries, which of them a person touched, and the draft they make.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/app_format.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_bill_amounts.dart';
import '../../domain/purchase_bill_presets.dart';
import '../../domain/purchase_order.dart';
import 'purchase_item_fields.dart';

/// The fields of a line a bill can be refused for; each name begins its field key.
enum BillLineProblem { gross, vat, tax, share, quantity }

/// The key of the field [name] of line [index]. The first line keeps the plain name.
String billLineKey(String name, int index) => index == 0 ? name : '$name-$index';

/// [value] as a person types it: without decimals where it has none.
String _plain(double value) => value == value.roundToDouble() ? value.toInt().toString() : value.toString();

/// One line of the bill as it is entered.
class BillLineEntry {
  /// An empty line, or the one of an [orderLine] when `fill` follows.
  BillLineEntry({this.orderLine});

  /// The line [l] of a saved draft. The presets change nothing in it, and it is sent as it was until a person does.
  factory BillLineEntry.ofSaved(PurchaseLineDraft l) {
    final e = BillLineEntry()..fill(l);
    final taxed = (l.taxCents ?? 0) > 0;
    final share = deductibleShareOf(taxCents: l.taxCents, deductibleCents: l.recoverableTaxCents);
    e
      ..percent = l.taxRatePercent ?? (l.taxCents == 0 ? 0 : null)
      // what may be deducted of a stated VAT stays a question where nobody answered it
      ..share.text = share != null ? _plain(share) : (taxed ? '' : '100')
      ..place = l.place
      ..purpose = PurchasePurpose.fromWire(l.recognitionKind)
      ..isService = l.isService
      ..vatTouched = true
      ..purposeTouched = true;
    return e
      .._saved = l
      .._savedAs = e._now;
  }

  /// The line [l] of an invoice a linked business sent. Its amounts and its VAT are the seller's and no preset changes them; its
  /// purpose and its deductible share follow the presets.
  factory BillLineEntry.ofDelivered(PurchaseLineDraft l) => BillLineEntry()
    ..fill(l)
    ..isService = l.isService
    .._sent = l
    ..vatTouched = true;

  // the line as a linked business sent it
  PurchaseLineDraft? _sent;

  /// Whether a linked business sent the line.
  bool get isDelivered => _sent != null;

  /// The VAT the seller states on a delivered line, in cents; null on any other line.
  int? get sentTaxCents => _sent?.taxCents;

  /// The line as it was sent, while its amount, its rate and its VAT still are the seller's: those are taken as they stand,
  /// whatever the rate would come to here.
  PurchaseLineDraft? _asSent(AppFormat format, String currency) {
    final sent = _sent;
    return sent != null && percent == sent.taxRatePercent && tax.text == _taxGiven && grossCents(format, currency) == sent.grossCents ? sent : null;
  }

  /// The line of the order this one charges; null for a line of its own.
  PurchaseOrderLine? orderLine;

  // the line as it was saved, and what its fields said then
  PurchaseLineDraft? _saved;
  Object? _savedAs;

  /// Everything the fields say, to tell whether any of it changed.
  Object get _now => (gross.text, tax.text, share.text, description.text, item.value, place, purpose, isService, percent);

  final gross = TextEditingController();

  /// The VAT printed on the paper; empty while it is worked out from the rate.
  final tax = TextEditingController();
  final share = TextEditingController(text: '100');
  final description = TextEditingController();
  final item = ValueNotifier<PurchaseItemEntry>((itemId: null, quantity: '', unit: ''));
  PurchasePlace? place;
  PurchasePurpose purpose = PurchasePurpose.operating;
  bool isService = false;

  /// The VAT rate; 0 is "No VAT", null is undecided.
  double? percent;

  // what a person chose: the presets leave it alone
  bool vatTouched = false;
  bool purposeTouched = false;
  String _shareGiven = '100';

  // what the form gave: anything else was typed
  String _grossGiven = '';
  String _descriptionGiven = '';
  String _taxGiven = '';
  PurchaseItemEntry _itemGiven = (itemId: null, quantity: '', unit: '');

  /// Whether a person changed anything of the line.
  bool get isTouched =>
      vatTouched ||
      purposeTouched ||
      place != null ||
      gross.text != _grossGiven ||
      description.text != _descriptionGiven ||
      tax.text != _taxGiven ||
      item.value != _itemGiven ||
      share.text != _shareGiven;

  /// Everything of the line that is typed, to rebuild what is worked out from it.
  Listenable get changes => Listenable.merge([gross, tax, share, description, item]);

  /// Puts the amount [cents] and the words [text] in, as a proposal nobody typed.
  void propose({int? cents, String? text}) {
    if (cents != null) gross.text = _grossGiven = centsToMajor(cents);
    if (text != null) description.text = _descriptionGiven = text;
  }

  /// Takes what [preset] says of the VAT where nobody chose it.
  void follow(BillVatPreset preset) {
    if (_saved != null) return;
    if (!vatTouched && percent != preset.percent) {
      percent = preset.percent;
      // the VAT of the order was printed for its own rate
      if (tax.text == _taxGiven) tax.text = _taxGiven = '';
    }
    if (share.text == _shareGiven) share.text = _shareGiven = _plain(preset.deductiblePct);
  }

  /// Starts at what a line already booked says, with the VAT [taxCents] of its paper; nothing of it was typed.
  void start({required int grossCents, required double? percent, required int? taxCents, required double sharePct}) {
    propose(cents: grossCents);
    this.percent = percent;
    share.text = _shareGiven = _plain(sharePct);
    _keepPrinted(grossCents, percent == 0 ? null : taxCents);
  }

  /// Takes the line [l] of the order.
  void fill(PurchaseLineDraft l) {
    propose(cents: l.grossCents, text: l.description);
    percent = l.taxRatePercent;
    item.value = _itemGiven = (itemId: l.item?.serviceId, quantity: _plain(l.chargedQuantity), unit: l.chargedUnit);
    _keepPrinted(l.grossCents, l.taxCents);
    _taxGiven = tax.text;
  }

  /// Charges [quantity] of the order line [l] instead of what stands here.
  void take(PurchaseOrderLine l, ExactQuantity quantity) {
    final amounts = billAmountsOf(l, quantity);
    item.value = (itemId: l.serviceId, quantity: quantity.text, unit: l.unit);
    gross.text = centsToMajor(amounts.grossCents);
    _keepPrinted(amounts.grossCents, amounts.taxCents);
  }

  /// Keeps [cents] as the printed VAT only where the rate gives another amount.
  void _keepPrinted(int grossCents, int? cents) {
    final worked = billLineAmounts(grossCents: grossCents, percent: percent ?? 0, deductiblePct: 100).taxCents;
    tax.text = cents == null || cents == worked ? '' : centsToMajor(cents);
  }

  /// The amount with VAT; null where it is no amount above zero.
  int? grossCents(AppFormat format, String currency) {
    final minor = format.readAmount(gross.text, currency: currency, allowNegative: false).minor;
    return minor != null && minor > 0 ? minor : null;
  }

  double? get _share => parseDecimalInput(share.text, grouping: false)?.toDouble();
  double? get _quantity => parseDecimalInput(item.value.quantity, grouping: false)?.toDouble();

  /// What the line comes to; null while its amount, rate or share is missing.
  BillLineAmounts? amounts(AppFormat format, String currency) {
    final cents = grossCents(format, currency);
    final (rate, deductible) = (percent, _share);
    if (cents == null || rate == null || deductible == null) return null;
    final printed = format.readAmount(tax.text, currency: currency, allowNegative: false).minor;
    return billLineAmounts(grossCents: cents, percent: rate, deductiblePct: deductible, taxCents: printed);
  }

  /// What the line is refused for; [withVat] is false for a business without VAT.
  List<BillLineProblem> problems(AppFormat format, String currency, {required bool withVat}) {
    final cents = grossCents(format, currency);
    final printed = format.readAmount(tax.text, currency: currency, allowNegative: false);
    final (rate, deductible, quantity) = (percent, _share, _quantity);
    final fits =
        printed.minor == null || cents == null || rate == null || rate == 0 || billTaxFits(grossCents: cents, percent: rate, taxCents: printed.minor!);
    final asSent = _asSent(format, currency) != null;
    return [
      if (cents == null) BillLineProblem.gross,
      if (withVat && rate == null && !asSent) BillLineProblem.vat,
      if (withVat && (printed.problem != null || !fits) && !asSent) BillLineProblem.tax,
      if (withVat && (deductible == null || deductible < 0 || deductible > 100)) BillLineProblem.share,
      if (item.value.itemId != null && !((quantity ?? 0) > 0)) BillLineProblem.quantity,
    ];
  }

  /// The line as the draft holds it; null while its amount is missing. A rate nobody chose yet states no tax.
  PurchaseLineDraft? draft(AppFormat format, String currency, {required bool withVat}) {
    if (_saved case final saved? when _savedAs == _now) return saved;
    final cents = grossCents(format, currency);
    if (cents == null) return null;
    final rate = withVat ? percent : 0.0;
    final deductible = _share ?? 100;
    var line = rate == null
        ? PurchaseLineDraft(grossCents: cents, description: description.text.trim(), recognitionKind: purpose.wire, place: place)
        : PurchaseLineDraft.atRate(
            grossCents: cents,
            percent: rate,
            deductiblePct: deductible,
            description: description.text.trim(),
            recognitionKind: purpose.wire,
            place: place,
          );
    final printed = format.readAmount(tax.text, currency: currency, allowNegative: false).minor;
    if (printed != null && (rate ?? 0) > 0) line = line.withPrintedTax(printed, deductiblePct: deductible);
    if (_asSent(format, currency)?.taxCents case final sentTax? when withVat) {
      line = PurchaseLineDraft(
        grossCents: cents,
        description: line.description,
        taxCents: sentTax,
        taxRatePercent: rate,
        // only the share is worked out here: the VAT is the seller's, whatever its rate
        recoverableTaxCents: deductibleTaxOf(sentTax, deductible),
        recognitionKind: line.recognitionKind,
        place: place,
      );
    }
    final (:itemId, quantity: _, :unit) = item.value;
    return line.charging(
      item: itemId == null ? null : PurchaseItem(serviceId: itemId, quantity: _quantity ?? 0, unit: unit.trim()),
      quantity: _quantity ?? 1,
      unit: unit.trim(),
      isService: isService,
    );
  }

  /// Picks the rate [rate]; null is "No VAT".
  void pickVat(VatRate? rate) {
    percent = rate?.percent ?? 0;
    vatTouched = true;
  }

  void dispose() {
    for (final c in [gross, tax, share, description]) {
      c.dispose();
    }
    item.dispose();
  }
}

/// The lines of a bill, at least one. Tells its listeners when a line comes, goes or takes a preset.
class BillLines extends ChangeNotifier {
  final List<BillLineEntry> all = [BillLineEntry()];

  /// Whether typed lines stayed beside those of the order picked last.
  bool kept = false;

  /// Runs [what] on the lines and tells it.
  void change(VoidCallback what) {
    what();
    notifyListeners();
  }

  /// Adds an empty line.
  void add() => change(() => all.add(BillLineEntry()));

  /// Removes line [index] and answers it, for its owner to dispose of once the fields are gone.
  BillLineEntry removeAt(int index) {
    final gone = all.removeAt(index);
    notifyListeners();
    return gone;
  }

  /// Puts [next] in place of the lines nobody touched and answers those; the touched ones stay in front and charge no order
  /// line any more. An empty line stands there where nothing else would.
  List<BillLineEntry> replaceUntouched(List<BillLineEntry> next) {
    final gone = [for (final l in all) if (!l.isTouched) l];
    all.removeWhere(gone.contains);
    for (final l in all) {
      l.orderLine = null;
    }
    all.addAll(next);
    kept = next.isNotEmpty && all.length > next.length;
    if (all.isEmpty) all.add(BillLineEntry());
    notifyListeners();
    return gone;
  }

  /// The line that charges the order line [l]: its own copy, else the one of the same item or the same words, else the first.
  BillLineEntry charging(PurchaseOrderLine l) =>
      all.where((e) => e.orderLine?.lineNo == l.lineNo).firstOrNull ??
      all.where((e) => l.serviceId != null && e.item.value.itemId == l.serviceId).firstOrNull ??
      all.where((e) => l.description.isNotEmpty && e.description.text == l.description).firstOrNull ??
      all.first;

  @override
  void dispose() {
    for (final l in all) {
      l.dispose();
    }
    super.dispose();
  }
}
