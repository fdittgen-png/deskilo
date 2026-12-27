// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a practitioner's record, and in the details of a room they hire: the customer the rooms they hire for their own
// clients are invoiced to, and the way to choose another. Shown to whoever issues invoices while rooms are hired out; without a customer the practitioner cannot
// reserve a room for their own clients, and the card says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/customer_name_text.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/billing_customer.dart' show BillingParty;
import '../../../money/presentation/was_member_text.dart';
import '../../../money/providers/billing_customer_providers.dart' show billingCustomersProvider;
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import '../../providers/session_room_hire_providers.dart';

/// What the choice of nobody carries: a menu's value is never null.
const _nobody = '';

/// The customer [practitionerId]'s room hire is invoiced to.
class SessionRoomHireCustomerCard extends ConsumerWidget {
  const SessionRoomHireCustomerCard({required this.workspaceId, required this.practitionerId, required this.name, super.key});

  final String workspaceId;
  final String practitionerId;

  /// The practitioner's name.
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(roomsHiredOutProvider) || !ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final links = ref.watch(roomHireCustomersProvider(workspaceId));
    final customers = ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    return Card(
      key: ValueKey('room-hire-customer-$practitionerId'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(l10n.sessionRoomHireCustomerTitle, style: Theme.of(context).textTheme.titleSmall)),
                HelpDot(l10n.sessionRoomHireCustomerTitle, anchor: HelpAnchor.sessionRoomHire),
              ],
            ),
            AsyncReadBody<Map<String, String>>.part(
              value: links,
              retryKey: const ValueKey('room-hire-customer-links-retry'),
              onRetry: () => ref.invalidate(roomHireCustomersProvider(workspaceId)),
              refusal: (error) => knownRefusalText(l10n, error),
              data: (linked) => AsyncReadBody<List<BillingParty>>.part(
                value: customers,
                retryKey: const ValueKey('room-hire-customer-retry'),
                onRetry: () => ref.invalidate(billingCustomersProvider(workspaceId)),
                refusal: (error) => knownRefusalText(l10n, error),
                data: (all) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(_words(l10n, linked[practitionerId], all), key: const ValueKey('room-hire-customer-state')),
                    const FormGap.small(),
                    // under the words, across the card: its label is long in some languages
                    OutlinedButton(
                      key: const ValueKey('room-hire-customer-choose'),
                      onPressed: () => choose(context, this, all, linked[practitionerId]),
                      child: Text(l10n.sessionRoomHireCustomerChoose),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The name of the customer [memberId] among [all], or that there is none any more, or none yet.
  static String _words(AppLocalizations l10n, String? memberId, List<BillingParty> all) => memberId == null
      ? l10n.sessionRoomHireCustomerNone
      : all.where((c) => c.subjectId == memberId).firstOrNull?.displayName ?? l10n.sessionRoomHireCustomerGone;

  /// The sheet the customer of [card]'s practitioner is chosen in among [all], on the one [held] now. A customer no longer
  /// used is offered only while it is the one held.
  static Future<void> choose(
    BuildContext context,
    SessionRoomHireCustomerCard card,
    List<BillingParty> all,
    String? held,
  ) async {
    final SessionRoomHireCustomerCard(:workspaceId, :practitionerId, :name) = card;
    final offered = [for (final c in all) if (!c.archived || c.subjectId == held) c]
      ..sort((a, b) => compareNames(a.displayName, b.displayName));
    var chosen = offered.any((c) => c.subjectId == held) ? held! : _nobody;
    final l10n = context.l10n;
    final save = MaterialLocalizations.of(context).saveButtonLabel;
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: name,
        submitLabel: save,
        submitKey: const ValueKey('room-hire-customer-save'),
        onSubmit: () async {
          try {
            await ref
                .read(sessionRoomHirePortProvider)
                .linkCustomer(workspaceId, practitionerId, chosen == _nobody ? null : chosen);
          } on Object catch (error, st) {
            TraceLogger.instance.warn('sessions', 'a practitioner could not be linked to a customer', error: error, stackTrace: st);
            return knownRefusalText(l10n, error) ?? l10n.sessionRoomReserveFailed;
          } finally {
            // whatever was answered, what was read before may be old
            if (ref.context.mounted) ref.invalidate(roomHireCustomersProvider(workspaceId));
          }
          return null;
        },
        builder: (context, refresh) => [
          Text(l10n.sessionRoomHireCustomerWhy),
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('room-hire-customer-field'),
            label: l10n.invoicingColCustomer,
            value: chosen,
            items: [
              (_nobody, l10n.sessionRoomHireCustomerNobody),
              for (final c in offered)
                (c.subjectId, nameWithWasMember(context, customerNameText(l10n, c.displayName), c.wasMember)),
            ],
            itemKey: (id) => ValueKey('room-hire-customer-${id == _nobody ? 'nobody' : id}'),
            onChanged: (id) {
              chosen = id ?? _nobody;
              refresh();
            },
          ),
        ],
      ),
    );
  }
}
