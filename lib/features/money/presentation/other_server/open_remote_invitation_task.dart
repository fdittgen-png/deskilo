// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invitation of a business on another server, opened: pasted or scanned, then the card of that business, the supplier or
// customer here that it is, and the agreement. Its text is a secret for one use and stays in the memory of this page: the
// field is let go with it, and a scanned text is never shown. Somebody who is no admin sees the card and reads who can agree.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierStatus;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/privacy/recording_banner.dart' show refusedWhileRecording;
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/scan/qr_scan_widget.dart';
import '../../../../core/scan/scan_camera_box.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/remote_link_providers.dart';
import '../../providers/supplier_providers.dart';
import '../widgets/new_billing_customer.dart';
import '../widgets/new_supplier.dart';
import 'remote_link_words.dart';

/// The supplier or the customer of this business an invitation is opened for.
typedef InvitedParty = ({RemoteSide side, String id});

/// Opens the page for an invitation somebody received. [party] is the record it was opened from; without one the person
/// chooses the record, or makes it, once the card is there.
Future<void> showOpenRemoteInvitation(BuildContext context, {required String workspaceId, InvitedParty? party}) =>
    showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => _OpenInvitationTask(workspaceId: workspaceId, party: party),
    );

/// Shows the camera until it reads an invitation, and gives its text; null when the person closed it. A code that is no
/// invitation is passed over.
@visibleForTesting
Future<String?> scanRemoteInvitation(BuildContext context) => showTask<String>(
  context,
  size: TaskSize.short,
  builder: (scan) => TaskChoice(
    key: const ValueKey('remote-invitation-scan-task'),
    title: scan.l10n.otherServerScan,
    content: ScanCameraBox(
      cameraKey: const ValueKey('remote-invitation-camera'),
      defaultFront: false,
      onCode: (code) {
        if (isRemoteInvitation(code) && (ModalRoute.of(scan)?.isCurrent ?? false)) Navigator.of(scan).pop(code);
      },
    ),
    actions: [
      TextButton(
        key: const ValueKey('remote-invitation-scan-close'),
        onPressed: () => Navigator.of(scan).maybePop(),
        child: Text(scan.l10n.commonCancel),
      ),
    ],
  ),
);

class _OpenInvitationTask extends ConsumerStatefulWidget {
  const _OpenInvitationTask({required this.workspaceId, required this.party});

  final String workspaceId;
  final InvitedParty? party;

  @override
  ConsumerState<_OpenInvitationTask> createState() => _OpenInvitationTaskState();
}

class _OpenInvitationTaskState extends ConsumerState<_OpenInvitationTask> {
  final _text = TextEditingController();
  late String _workspaceId = widget.workspaceId;

  /// One id for this page: pressed again after a lost answer, it agrees once.
  final _requestId = newRequestId();
  OpenedInvitation? _opened;
  late String? _partyId = widget.party?.id;
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Says whether a step runs, and why the last one did not happen.
  void _show({required bool busy, String? problem}) => setState(() {
    _busy = busy;
    _problem = problem;
  });

  /// Runs [step] with the page busy.
  Future<void> _step(Future<String?> Function() step) async {
    _show(busy: true);
    final problem = await step();
    if (mounted) _show(busy: false, problem: problem);
  }

  /// Asks the other server who is behind the invitation.
  Future<void> _open() => _step(() async {
    final l10n = context.l10n;
    if (!isRemoteInvitation(_text.text)) return l10n.refusalOtherServerInvitation;
    final outcome = await ref.read(remoteLinkCommandProvider).open(_workspaceId, _text.text);
    if (!mounted) return null;
    if (outcome case CommandDone(:final value)) {
      final asked = widget.party;
      if (asked != null && asked.side != value.side) {
        return value.side == RemoteSide.buyer ? l10n.otherServerWantsSupplier : l10n.otherServerWantsCustomer;
      }
      _opened = value;
      if (value.renews) _partyId = await _linkedParty() ?? _partyId;
    }
    return remoteLinkProblem(l10n, outcome);
  });

  /// Throws away the opened invitation and opens it again: filming began or ended, so the true words must go or come back.
  void _openAnew() {
    if (_opened == null) return;
    setState(() => _opened = null);
    if (!_busy) unawaited(_open());
  }

  /// The record of the connection the invitation renews; null when it cannot be read, and then the person chooses.
  Future<String?> _linkedParty() async {
    final id = remoteInvitationLink(_text.text);
    final outcome = await ref.read(remoteLinkCommandProvider).read(_workspaceId);
    return outcome is CommandDone<RemoteLinks>
        ? outcome.value.links.where((l) => l.id == id).firstOrNull?.partyId
        : null;
  }

  /// Agrees for the record chosen.
  Future<void> _accept(OpenedInvitation opened) => _step(() async {
    // what is shown while the app is filmed is invented: nothing is agreed to on it
    if (refusedWhileRecording(context, ref)) return null;
    final l10n = context.l10n;
    final party = _partyId;
    if (party == null) return l10n.otherServerPickMissing;
    final outcome = await ref
        .read(remoteLinkCommandProvider)
        .accept(_workspaceId, _text.text, opened.side, party, _requestId);
    if (!mounted) return null;
    unawaited(savedTo(ref, const ['remote_business_links']));
    if (outcome is! CommandDone<void>) return remoteLinkProblem(l10n, outcome);
    _text.clear();
    TaskSession.maybeOf(context)?.completed();
    AppSnack.success(context, l10n.otherServerAccepted);
    await Navigator.of(context).maybePop();
    return null;
  });

  /// Reads the code with the camera; a code that is no invitation is passed over.
  Future<void> _scan() async {
    final code = await scanRemoteInvitation(context);
    if (code == null || !mounted) return;
    _text.text = code;
    await _open();
  }

  /// The form of a new supplier or customer, filled in with what the other business says.
  Future<void> _newRecord(OpenedInvitation opened) async {
    // the invented name would be saved as the true one
    if (refusedWhileRecording(context, ref)) return;
    final business = opened.business;
    final values = (name: business.name ?? '', tax: business.taxNumber ?? '', country: business.country ?? '');
    final String? made;
    if (opened.side == RemoteSide.buyer) {
      made = await NewSupplierFlow(ref, workspaceId: _workspaceId).addFilled(context, (
        party: PartyValues(
          name: values.name,
          vatId: values.tax,
          address: (street: '', postalCode: '', city: '', country: values.country, subdivision: ''),
        ),
        contact: '',
      ));
    } else {
      made = (await NewBillingCustomerFlow(ref, workspaceId: _workspaceId).add(
        context,
        start: BillingPartyDraft(company: values.name, vatId: values.tax, countryCode: values.country),
      ))?.subjectId;
    }
    if (made != null && mounted) setState(() => _partyId = made);
  }

  @override
  Widget build(BuildContext context) {
    // the form of a new supplier or customer reads the business at once; it is ready by then
    ref.watch(readyWorkspaceContextProvider);
    ref.listen(recordingPrivacyProvider, (_, _) => _openAnew());
    final l10n = context.l10n;
    final opened = _opened;
    final mayAgree = ref.watch(remoteLinksProvider(_workspaceId)).settled?.mayAgree ?? false;
    return TaskChoice(
      key: const ValueKey('remote-invitation-open-task'),
      title: l10n.otherServerOpen,
      help: HelpDot(l10n.otherServerOpen, anchor: MoneyHelpAnchor.moneyOtherServerOpen),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (opened == null) ..._first(context) else ..._second(context, opened, mayAgree: mayAgree),
          if (_problem case final problem?) RemoteLinkProblem(problem, key: const ValueKey('remote-invitation-open-problem')),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('remote-invitation-open-close'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        if (opened == null)
          FilledButton(
            key: const ValueKey('remote-invitation-show'),
            onPressed: _busy ? null : _open,
            child: Text(l10n.otherServerShow),
          )
        else if (mayAgree)
          FilledButton(
            key: const ValueKey('remote-invitation-agree'),
            onPressed: _busy ? null : () => _accept(opened),
            child: Text(l10n.otherServerAgree),
          ),
      ],
    );
  }

  /// The business that is connected, and the text or the code of the invitation.
  List<Widget> _first(BuildContext context) {
    final l10n = context.l10n;
    final mine = ref.watch(myWorkspacesProvider).settled ?? const <Workspace>[]; // empty-ok: the business of the page stays
    return [
      Text(l10n.otherServerOpenHint),
      const FormGap(),
      if (widget.party == null && mine.length > 1) ...[
        AppDropdownField<String>(
          key: const ValueKey('remote-invitation-business'),
          label: l10n.otherServerWhich,
          value: _workspaceId,
          items: [for (final w in mine) (w.id, w.name)],
          onChanged: _busy ? null : (id) => setState(() => _workspaceId = id ?? _workspaceId),
        ),
        const FormGap(),
      ],
      AppTextField(
        key: const ValueKey('remote-invitation-field'),
        controller: _text,
        label: l10n.otherServerInvitation,
        // an invitation pasted while the app is filmed is not readable; a hidden text has one line
        obscureText: ref.watch(recordingPrivacyProvider),
        maxLines: ref.watch(recordingPrivacyProvider) ? 1 : 3,
        minLines: 1,
        autocorrect: false,
        enabled: !_busy,
      ),
      if (qrScanSupported) ...[
        const FormGap.small(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey('remote-invitation-scan'),
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l10n.otherServerScan),
          ),
        ),
      ],
    ];
  }

  /// The card of the other business, the record it is here, and who can agree.
  List<Widget> _second(BuildContext context, OpenedInvitation opened, {required bool mayAgree}) {
    final renewsOwn = opened.renews && _partyId != null;
    return [
      OtherBusinessCard(business: opened.business, oldServer: opened.oldServer),
      const FormGap(),
      if (!mayAgree)
        Text(context.l10n.otherServerOnlyAdmin, key: const ValueKey('remote-invitation-only-admin'))
      else if (widget.party == null && !renewsOwn)
        ..._recordChoice(context, opened),
    ];
  }

  /// The own suppliers or customers the business behind the invitation can be: id and name.
  List<(String, String)> _records(RemoteSide side) => side == RemoteSide.buyer
      ? [for (final s in ref.watch(suppliersProvider(_workspaceId)).settledRead.value ?? const <Supplier>[]) // empty-ok: a new one can be made
          if (s.status == SupplierStatus.active) (s.id, s.name)]
      : [for (final c in ref.watch(billingCustomersProvider(_workspaceId)).settledRead.value ?? const <BillingParty>[]) // empty-ok: as above
          if (!c.archived && !c.oneTime) (c.subjectId, c.displayName)];

  /// Which own supplier or customer the business is: one that is there, or a new one filled in from the card.
  List<Widget> _recordChoice(BuildContext context, OpenedInvitation opened) {
    final l10n = context.l10n;
    final supplier = opened.side == RemoteSide.buyer;
    final records = _records(opened.side);
    return [
      AppDropdownField<String>(
        key: const ValueKey('remote-invitation-party'),
        label: supplier ? l10n.otherServerPickSupplier : l10n.otherServerPickCustomer,
        value: records.any((r) => r.$1 == _partyId) ? _partyId : null,
        items: records,
        onChanged: _busy ? null : (id) => setState(() => _partyId = id),
      ),
      const FormGap.small(),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('remote-invitation-new-party'),
          onPressed: _busy ? null : () => _newRecord(opened),
          icon: const Icon(Icons.add),
          label: Text(supplier ? l10n.projectsNewSupplier : l10n.documentCustomerNew),
        ),
      ),
    ];
  }
}
