// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that puts one business to rest: its number, then the business itself with what is half done in it, then why and a note.
// The button waits until the business is shown and nothing of it is half done.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/business_rest.dart';
import '../../providers/businesses_at_rest_providers.dart';
import 'instance_businesses_at_rest.dart';

/// The form's fields, by their keys.
const _numberField = 'number';
const _noteField = 'note';

/// The longest note the server keeps.
const _noteLength = 500;

/// One kind of what is half done, with its number, in words.
@visibleForTesting
String restObstacleText(AppLocalizations l10n, RestObstacle kind, int count) => switch (kind) {
  RestObstacle.messageToOtherServer => l10n.businessRestLeftMessage(count),
  RestObstacle.einvoiceHandedOver => l10n.businessRestLeftEinvoice(count),
  RestObstacle.purchaseOrderOnItsWay => l10n.businessRestLeftPurchase(count),
  RestObstacle.invoiceOnItsWay => l10n.businessRestLeftInvoice(count),
  RestObstacle.reminderOnItsWay => l10n.businessRestLeftReminder(count),
  RestObstacle.import => l10n.businessRestLeftImport(count),
  RestObstacle.cardPaymentAtTheTill => l10n.businessRestLeftCard(count),
  RestObstacle.openTill => l10n.businessRestLeftTill(count),
  RestObstacle.einvoicesBeingFetched => l10n.businessRestLeftFetchInvoices,
  RestObstacle.paymentsBeingCompared => l10n.businessRestLeftCompare,
  RestObstacle.payoutsBeingFetched => l10n.businessRestLeftPayouts,
  RestObstacle.unknown => l10n.businessRestLeftUnknown(count),
};

/// The form of putting a business to rest.
class RestBusinessForm extends ConsumerStatefulWidget {
  const RestBusinessForm({required this.resting, super.key});

  /// The numbers of the businesses that rest already.
  final Set<String> resting;

  @override
  ConsumerState<RestBusinessForm> createState() => _RestBusinessFormState();
}

class _RestBusinessFormState extends ConsumerState<RestBusinessForm> {
  final _fields = FormControllers({_numberField: '', _noteField: ''});

  /// The business shown, for the number [_shownFor]; none while the number was changed or nothing was read.
  BusinessLook? _look;
  String _shownFor = '';
  String? _problem;
  bool _reading = false;
  RestReason _reason = RestReason.movingAway;

  String get _number => _fields.text(_numberField).trim();

  bool get _restsAlready => widget.resting.contains(_look?.id);

  /// Whether the business shown can go to rest now.
  bool get _ready => _look != null && !_restsAlready && _look!.left.isEmpty && !_reading;

  @override
  void initState() {
    super.initState();
    _fields[_numberField].addListener(_numberTyped);
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// Another number is another business: what was shown goes, so nobody rests a business they did not see.
  void _numberTyped() {
    if (_number == _shownFor || (_look == null && _problem == null)) return;
    setState(() {
      _look = null;
      _problem = null;
    });
  }

  /// Reads the business of the number and shows it, or says why there is none.
  Future<void> _show() async {
    final l10n = context.l10n;
    final asked = _number;
    setState(() => _reading = true);
    BusinessLook? found;
    final problem = await guardSave(
      domain: 'instance',
      message: 'business not read',
      action: () async => found = await ref.read(lookAtBusinessProvider)(asked),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.businessRestNotRead,
    );
    if (!mounted) return;
    setState(() {
      _reading = false;
      // the number was changed while the answer was on its way
      if (asked != _number) return;
      _shownFor = asked;
      _look = found;
      _problem = found == null ? problem ?? l10n.businessRestNotRead : null;
    });
  }

  /// Puts the business shown to rest. When it is refused the business is read again, so what began meanwhile is listed.
  Future<String?> _rest() async {
    final l10n = context.l10n;
    final problem = await guardSave(
      domain: 'instance',
      message: 'business not put to rest',
      action: () => ref.read(restBusinessProvider)(_look!.id, reason: _reason, note: _fields.text(_noteField).trim()),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.businessRestNotDone,
    );
    if (problem != null && mounted) await _show();
    return problem;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.businessRestPut,
      submitLabel: l10n.businessRestPut,
      submitKey: const ValueKey('business-rest-save'),
      submitWaits: !_ready,
      onSubmit: _rest,
      builder: (context, _) => [
        Text(l10n.businessRestPutHint),
        const FormGap(),
        AppTextField(
          key: const ValueKey('business-rest-number'),
          controller: _fields[_numberField],
          fieldKey: _numberField,
          label: l10n.businessRestNumber,
          helper: l10n.businessRestNumberHelp,
          autocorrect: false,
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            key: const ValueKey('business-rest-look'),
            onPressed: _reading ? null : _show,
            child: Text(l10n.businessRestLook),
          ),
        ),
        if (_problem case final problem?) FieldProblem(key: const ValueKey('business-rest-problem'), text: problem),
        if (_look case final look?) ..._shown(l10n, look),
      ],
    );
  }

  /// The business [look] and, when nothing keeps it from resting, why it rests and the note.
  List<Widget> _shown(AppLocalizations l10n, BusinessLook look) => [
    const FormGap(),
    Text(look.name, key: const ValueKey('business-rest-name'), style: Theme.of(context).textTheme.titleMedium),
    Text(look.hasTestRoom ? l10n.businessRestWithTest : l10n.businessRestNoTest),
    if (_restsAlready) FieldProblem(key: const ValueKey('business-rest-already'), text: l10n.businessRestAlready),
    if (look.left.isNotEmpty) ...[
      const SizedBox(height: AppSpacing.sm),
      Text(l10n.businessRestLeft, key: const ValueKey('business-rest-left')),
      for (final (:kind, :count) in look.left) Text('• ${restObstacleText(l10n, kind, count)}'),
    ],
    if (look.left.isEmpty && !_restsAlready) ...[
      const FormGap(),
      Text(l10n.businessRestReason),
      AppRadioRows<RestReason>(
        key: const ValueKey('business-rest-reasons'),
        rows: [
          for (final reason in RestReason.chosen)
            AppRadioRow(
              value: reason,
              key: ValueKey('business-rest-reason-${reason.wire}'),
              title: Text(restReasonText(l10n, reason)),
            ),
        ],
        selected: _reason,
        onSelected: (reason) => setState(() => _reason = reason),
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('business-rest-note'),
        controller: _fields[_noteField],
        fieldKey: _noteField,
        label: l10n.businessRestNote,
        helper: l10n.businessRestNoteHelp,
        maxLength: _noteLength,
        minLines: 1,
        maxLines: 4,
      ),
    ],
  ];
}
