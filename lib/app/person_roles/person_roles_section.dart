// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Roles here", on the page of a member and on the record of a customer: a line for each role the person has and the reader
// may see, with its days, and the roles that can be added. A role is no right: nothing here gives access to anything.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/feature_sheets.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_kit.dart';
import '../../features/members/domain/employment.dart';
import '../../features/members/presentation/widgets/employment_sheets.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/presentation/screens/money_view_data.dart';
import '../../features/money/presentation/was_member_text.dart';
import '../../features/money/presentation/widgets/customer_becomes_member.dart';
import '../../features/money/presentation/widgets/former_member_customer_task.dart';
import '../../features/money/presentation/widgets/new_supplier.dart';
import '../../features/money/presentation/widgets/supplier_party_member_card.dart';
import '../../features/sessions/presentation/session_practitioners_screen.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/providers/business_date_provider.dart';
import 'person_roles.dart';

/// The roles of the person [who]. On the record of a customer [customer] is that record and [onEdit] opens its form, null
/// for who only reads it; on the page of a member both are null.
class PersonRolesSection extends ConsumerWidget {
  const PersonRolesSection({required this.who, this.customer, this.onEdit, super.key});

  final PersonKey who;
  final BillingParty? customer;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = PersonRoles.watch(ref, who);
    if (roles.member?.isKiosk ?? false) return const SizedBox.shrink();
    final l10n = context.l10n;
    final add = _additions(context, ref, roles);
    return FormSection(
      key: const ValueKey('person-roles'),
      title: l10n.personRolesTitle,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.personRolesNoAccess, style: Theme.of(context).textTheme.bodySmall)),
            HelpDot(l10n.personRolesTitle, anchor: HelpAnchor.membersRolesHere),
          ],
        ),
        ..._lines(context, ref, roles),
        // several failed reads are one message, and one tap reads them all again
        if (roles.failed.firstOrNull case (_, final error)?)
          ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('person-roles-retry'),
            onRetry: () {
              for (final (provider, _) in roles.failed) {
                ref.invalidate(provider);
              }
            },
          ),
        if (add.isNotEmpty) ...[
          const FormGap.small(),
          Text(l10n.memberRolesAdd, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: add),
        ],
      ],
    );
  }

  /// A line for each role, in one order on both pages.
  List<Widget> _lines(BuildContext context, WidgetRef ref, PersonRoles roles) {
    final l10n = context.l10n;
    final id = who.personId;
    final party = customer ?? roles.party;
    final member = roles.member;
    final left = member?.status == MemberStatus.exited || (customer?.wasMember != null);
    final isMember = roles.isMember || (customer != null && !customer!.isCustomer);
    final onRecord = customer != null;
    return [
      if (customer?.isCustomer ?? roles.isCustomer)
        _line(
          key: ValueKey(!onRecord && left ? 'former-member-customer' : 'person-role-customer'),
          icon: Icons.receipt_long_outlined,
          title: !onRecord && left ? l10n.formerMemberIsCustomer : l10n.personRoleCustomer,
          when: party?.archived ?? false ? l10n.personRoleEnded : null,
          onTap: onRecord || roles.party == null ? null : () => context.push(Routes.moneyCustomer(id)),
        ),
      ?_membership(context, ref, roles, runs: isMember, left: left),
      for (final teacher in roles.teachers) _TeacherLine(workspaceId: who.workspaceId, teacher: teacher),
      if (roles.employment case final employment? when employment.terms?.isNotEmpty ?? employment.employed ?? false)
        _line(
          key: const ValueKey('person-role-employed'),
          icon: Icons.work_outline,
          title: l10n.personRoleEmployed,
          when: _employedDays(context, employment.terms ?? const []),
        ),
      SupplierRoleTile(workspaceId: who.workspaceId, memberId: id, customer: customer),
    ];
  }

  /// The membership: since when it runs, or until when it did; null for a customer who never was a member. On the record of
  /// a customer it leads to the page of the member.
  Widget? _membership(BuildContext context, WidgetRef ref, PersonRoles roles, {required bool runs, required bool left}) {
    if (!runs && !left) return null;
    final l10n = context.l10n, joined = roles.member?.joinedAt;
    final onRecord = customer != null;
    return _line(
      key: ValueKey(switch ((runs, onRecord)) {
        (true, true) => 'billing-customer-member-page',
        (true, false) => 'person-role-member',
        (false, _) => 'billing-customer-was-member',
      }),
      icon: Icons.badge_outlined,
      title: runs && onRecord ? l10n.billingCustomerMemberIs : l10n.personRoleMember,
      when: runs
          ? _days(context, joined == null ? null : ref.watch(businessDateOfProvider)(joined), null)
          : wasMemberText(context, customer?.wasMember ?? (until: roles.facts?.leftOn)),
      onTap: onRecord && MoneyViewData.mayOpenMembers(ref)
          ? () => openMemberProfile(context, ref, memberId: who.personId)
          : null,
    );
  }

  /// The days of an employment from the first of its [terms] to the last; an end is named only when every one ends.
  static String? _employedDays(BuildContext context, List<EmploymentTerm> terms) => terms.isEmpty
      ? null
      : _days(
          context,
          terms.any((t) => t.validFrom == null) ? null : _first([for (final t in terms) t.validFrom!]),
          terms.any((t) => t.validUntil == null) ? null : _lastDay([for (final t in terms) t.validUntil!]),
        );

  /// A button for each role that is missing and that the reader may give, each opening the form that exists.
  List<Widget> _additions(BuildContext context, WidgetRef ref, PersonRoles roles) {
    final l10n = context.l10n;
    final facts = roles.facts;
    final party = customer;
    Widget add(Key key, IconData icon, String label, Future<void> Function() open) =>
        OutlinedButton.icon(key: key, onPressed: () => unawaited(open()), icon: Icon(icon), label: Text(label));
    return [
      if (party == null && facts != null && facts.possible && facts.asks)
        add(const ValueKey('former-member-keep'), Icons.receipt_long_outlined, formerMemberActionText(context, facts), () =>
            showKeepFormerMember(context, workspaceId: who.workspaceId, memberId: who.personId, name: roles.name, facts: facts)),
      if (party != null && onEdit != null && party.isCustomerOnly && !party.archived && MoneyViewData.mayMakeMembers(ref))
        MakeMemberButton(workspaceId: who.workspaceId, customer: party, onEdit: onEdit!),
      if (roles.mayTeach)
        add(const ValueKey('person-role-add-teacher'), Icons.school_outlined, l10n.personRoleTeacher, () =>
            SessionPractitionersScreen.openNew(context, ref, who.workspaceId, member: (id: who.personId, name: roles.name))),
      if (roles.mayEmploy)
        add(const ValueKey('person-role-add-employed'), Icons.work_outline, l10n.personRoleEmployed, () =>
            showEmploymentTermSheet(context, place: (workspaceId: who.workspaceId, memberId: who.personId), read: roles.employment!)),
      if (roles.maySupply)
        add(const ValueKey('person-role-add-supplier'), Icons.local_shipping_outlined, l10n.purchasesSupplier, () =>
            NewSupplierFlow(ref, workspaceId: who.workspaceId)
                .addForPerson(context, personId: who.personId, name: roles.name, details: roles.party?.draft)),
    ];
  }
}

/// The teacher the person is, since the first day of their engagements, with the way to the teachers.
class _TeacherLine extends ConsumerWidget {
  const _TeacherLine({required this.workspaceId, required this.teacher});

  final String workspaceId;
  final SessionPractitioner teacher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final of = practitionerEngagementsProvider((workspaceId: workspaceId, practitionerId: teacher.id));
    // an unread or unstated engagement leaves the line without a day
    final starts = [
      for (final e in ref.watch(of).value ?? const <PractitionerEngagement>[]) ?e.validFrom, // empty-ok: only the day is missing
    ];
    return _line(
      key: ValueKey('member-role-teacher-${teacher.id}'),
      icon: Icons.school_outlined,
      title: l10n.memberRoleTeacher(teacher.displayName),
      when: teacher.retired ? l10n.personRoleEnded : _days(context, starts.isEmpty ? null : _first(starts), null),
      onTap: () => context.push(Routes.sessionPractitioners),
    );
  }
}

/// One role: what it is, [when] it holds, and with [onTap] the way to its record.
Widget _line({required Key key, required IconData icon, required String title, String? when, VoidCallback? onTap}) => ListTile(
  key: key,
  contentPadding: EdgeInsets.zero,
  leading: Icon(icon),
  title: Text(title),
  subtitle: when == null ? null : Text(when),
  trailing: onTap == null ? null : const Icon(Icons.chevron_right),
  onTap: onTap,
);

/// The earliest of [days].
DateTime _first(List<DateTime> days) => days.reduce((a, b) => a.isBefore(b) ? a : b);

/// The last day of a role whose parts end before the days [ends].
DateTime _lastDay(List<DateTime> ends) {
  final end = ends.reduce((a, b) => a.isAfter(b) ? a : b);
  return DateTime(end.year, end.month, end.day - 1);
}

/// The days of a role in words, null when none is known.
String? _days(BuildContext context, DateTime? from, DateTime? until) {
  final l10n = context.l10n;
  final day = personalFormatOf(context).dates(DateShape.date).format;
  return switch ((from, until)) {
    (null, null) => null,
    (final from?, null) => l10n.personRoleSince(day(from)),
    (null, final until?) => l10n.personRoleUntil(day(until)),
    (final from?, final until?) => l10n.personRoleFromTo(day(from), day(until)),
  };
}
