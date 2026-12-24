// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/i18n/reference_when.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/note_money_records.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/domain/event_decision.dart';
import '../../../events/presentation/event_labels.dart';
import '../../../events/providers/event_providers.dart';
import '../../domain/member_note_refs.dart';
import '../../providers/workspace_providers.dart';
import '../reference_locale.dart';
import 'note_record_open.dart';
import 'ref_picker_sheet.dart';

/// What a record reference of one kind can point at.
///
/// Every choice carries TWO labels, and they are never interchangeable:
///
///   * [candidates] hold the one shown in the picker, written in the
///     reader's own language — it is read once and thrown away;
///   * [baked] holds the one written into the message, which #1179
///     settled is the WORKSPACE's language, because a reference label
///     is frozen at composition and every later reader gets it.
///
/// Extracted from the composer (#1179): building these lists is a
/// different job from editing a message, it is the half that grew, and
/// it is the half a test can reach without a text field.
typedef NoteRecordChoices = ({
  List<RefCandidate> candidates,
  Map<String, String> baked,
  // The baked label with the people as the page names them, where that is another one: while the app is being filmed.
  Map<String, String> shown,
  // The dimensions the candidates can be filtered by, and how an amount
  // is written for the range filter (#2234).
  List<RefFacet> facets,
  String Function(int cents)? formatAmount,
});

/// The name [names] has for [id], else [other].
String _named(Map<String, String> names, String? id, [String other = '']) => names[id] ?? other;

/// Everything of [kind] this member may reference right now.
///
/// Reads providers and awaits, so the CALLER re-checks `mounted` before
/// using the result — this function has no widget to be disposed with.
Future<NoteRecordChoices> noteRecordChoices(
  WidgetRef ref,
  BuildContext context,
  NoteRecordKind kind,
) async {
  final l10n = context.l10n;
  final reader = appFormatOf(context);
  final localeName = Localizations.maybeLocaleOf(context)?.toString();
  final bakedLocale = referenceLocale(ref, context);
  // Waited for first: everything of the business is read after it.
  final bakedL10n = await referenceL10n(ref, context);
  final candidates = <RefCandidate>[];
  final baked = <String, String>{};
  final shown = <String, String>{};
  // the stored label names the true people, whatever the page shows
  final trueNames = await ref.read(memberNamesAsSentProvider);
  var facets = <RefFacet>[];
  String Function(int cents)? formatAmount;
  RefFacet facet(String key, String label, {bool quick = false}) => RefFacet(key: key, label: label, quick: quick);
  RefFacetValue month(DateTime at) {
    final id = yearMonth(at.year, at.month);
    return (id: id, label: id);
  }

  switch (kind) {
    case NoteRecordKind.alert:
    case NoteRecordKind.validation:
      final events = await ref.read(eventsProvider.future);
      final names = ref.read(memberNamesProvider).settled ?? const <String, String>{};
      final decisions = ref.read(eventDecisionsProvider).value ?? const <String, List<EventDecision>>{};
      for (final event in events) {
        // A validation reference is about a decision: an event nobody
        // was ever asked about has no trail to point at.
        if (kind == NoteRecordKind.validation &&
            !event.isPending &&
            (decisions[event.id] ?? const []).isEmpty) {
          continue;
        }
        final who = _named(names, event.subjectMemberId);
        String label(AppLocalizations strings, String? locale, String person, {AppFormat? reader}) {
          final when = referenceWhen(event.createdAt, locale, reader: reader);
          return [eventTypeLabel(strings, event.type), person, when].where((p) => p.isNotEmpty).join(' · ');
        }

        baked[event.id] = label(bakedL10n, bakedLocale, _named(trueNames, event.subjectMemberId));
        shown[event.id] = label(bakedL10n, bakedLocale, who);
        final created = event.createdAt.toLocal();
        candidates.add(refCandidate(
          id: event.id,
          label: label(l10n, localeName, who, reader: reader),
          icon: noteRecordIcon(kind),
          extraKeywords: event.status.name,
          at: created,
          facets: {
            'status': event.isPending
                ? (id: 'pending', label: l10n.memberStatusPending)
                : (id: 'decided', label: l10n.refStatusDecided),
            'type': (
              id: event.type.name,
              label: eventTypeLabel(l10n, event.type),
            ),
            if (who.isNotEmpty)
              'person': (id: event.subjectMemberId, label: who),
            'month': month(created),
          },
        ));
      }
      facets = [
        facet('status', l10n.refFacetStatus, quick: true),
        facet('type', l10n.refFacetType),
        facet('person', l10n.refFacetPerson),
        facet('month', l10n.reserveMonthView),
      ];
    case NoteRecordKind.invoice:
    case NoteRecordKind.refund:
      final invoices = await ref.read(noteMoneyRecordsProvider).invoices(ref);
      final names = ref.read(memberNamesProvider).settled ?? const <String, String>{};
      final moneyOf = moneyFormat(
          ref.read(currentWorkspaceProvider).value?.currencyCode, locale: ref.read(appFormatProvider).locale);
      formatAmount = moneyOf.formatMinor;
      for (final (:invoice, :customer, standing: where) in invoices) {
        // A number, a name and a period: nothing here is translated, so
        // the two languages produce the same words.
        String labelOf(String person) =>
            [invoice.number, person, invoice.period ?? ''].where((p) => p.isNotEmpty).join(' · ');
        final person = _named(names, invoice.memberId, invoice.memberName);
        final label = labelOf(person);
        baked[invoice.id] = labelOf(_named(trueNames, invoice.memberId, customer));
        shown[invoice.id] = label;
        // Where it stands: still owed, settled, refunded or cancelled —
        // the same derivation the archive and the open cards use.
        final standing = switch (where) {
          NoteInvoiceStanding.open => (id: 'open', label: l10n.refStatusOpen),
          NoteInvoiceStanding.paid => (id: 'paid', label: l10n.refStatusPaid),
          NoteInvoiceStanding.refunded => (id: 'refunded', label: l10n.refStatusRefunded),
          NoteInvoiceStanding.cancelled => (id: 'cancelled', label: l10n.refStatusCancelled),
        };
        candidates.add(refCandidate(
          id: invoice.id,
          label: label,
          detail: invoice.title.isEmpty ? null : invoice.title,
          icon: noteRecordIcon(kind),
          extraKeywords: standing.label,
          amountCents: invoice.totalCents,
          at: invoice.issuedAt,
          facets: {
            'status': standing,
            'type': invoice.isCreditNote
                ? (
                    id: 'credit_note',
                    label: l10n.refTypeCreditNote,
                  )
                : (id: 'invoice', label: l10n.invoicePdfTitle),
            if (person.isNotEmpty) 'person': (id: invoice.memberId, label: person),
            'month': invoice.period != null
                ? (id: invoice.period!, label: invoice.period!)
                : month(invoice.issuedAt),
          },
        ));
      }
      facets = [
        facet('status', l10n.refFacetStatus, quick: true),
        facet('person', l10n.refFacetPerson),
        facet('month', l10n.reserveMonthView),
        facet('type', l10n.refFacetType),
      ];
    case NoteRecordKind.payment:
      final ledger = await ref.read(noteMoneyRecordsProvider).myLedger(ref);
      final money = moneyFormat(
          ref.read(currentWorkspaceProvider).value?.currencyCode, locale: ref.read(appFormatProvider).locale);
      final seen = <String>{};
      for (final entry in ledger) {
        if (entry.kind != LedgerKind.credit ||
            entry.category != LedgerCategory.payment) {
          continue;
        }
        // The reference names the MONTH: that is the page a payment
        // opens on, and two payments in one month share it.
        if (!seen.add(entry.period)) continue;
        String label(AppLocalizations strings) =>
            '${strings.eventTypePayment} · '
            '${entry.period} · ${money.formatMinor(entry.amountCents)}';
        baked[entry.period] = label(bakedL10n);
        candidates.add(refCandidate(
          id: entry.period,
          label: label(l10n),
          detail: entry.description.isEmpty ? null : entry.description,
          icon: noteRecordIcon(kind),
          amountCents: entry.amountCents,
          at: entry.createdAt.toLocal(),
          facets: {'month': (id: entry.period, label: entry.period)},
        ));
      }
      formatAmount = money.formatMinor;
      facets = [facet('month', l10n.reserveMonthView, quick: true)];
  }
  return (
    candidates: candidates,
    baked: baked,
    shown: shown,
    facets: facets,
    formatAmount: formatAmount,
  );
}
