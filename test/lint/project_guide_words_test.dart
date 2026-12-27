// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The user guide tells how the work of a project is chosen, invoiced and closed, which documents the project has and how an
// order names it, and how members record their own time and how it is decided. It names the buttons and fields a person
// presses for it; this holds these names to the app's own texts in every language, so that a renamed button fails here.
import 'dart:io';
import 'dart:ui';

import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _anchor = '<!-- anchor: user.invoicing.projects -->';

/// The guide's section on running a customer project in [language], or the one below [anchor] of the chapter [file].
String _section(String language, {String anchor = _anchor, String file = 'user/08-owner-tax-invoicing'}) {
  final chapter = File('docs/guide/$file.$language.md').readAsStringSync();
  final from = chapter.indexOf(anchor);
  expect(from, isNonNegative, reason: 'the section $anchor moved');
  return chapter.substring(from + anchor.length).split('<!-- anchor: ').first;
}

/// Which of [names] the text [section] does not name in bold, as the guide writes what is pressed.
List<String> _missing(List<String> names, String section) => [
  for (final name in names)
    if (!section.contains('**$name**')) name,
];

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;
    test('the guide names what a person presses to invoice and close a project ($language)', () {
      final l10n = lookupAppLocalizations(locale);
      final section = _section(language);
      final names = [
        l10n.projectsInvoice,
        l10n.projectsSalesPlanned,
        l10n.purchaseOrderColumnTotal,
        l10n.standaloneInvoiceServiceDate,
        l10n.projectsCreateDraft,
        l10n.permManagePurchases,
        l10n.projectsNotBillable,
        l10n.projectsBillable,
        l10n.standaloneInvoiceLineGoods,
        l10n.projectsClose,
        l10n.bankReopenConfirm,
      ];
      expect(_missing(names, section), isEmpty);
    });

    test('the guide names the documents of a project and the way an order names it ($language)', () {
      final l10n = lookupAppLocalizations(locale);
      final names = [
        l10n.ordersTitle,
        l10n.moneySectionDocuments,
        l10n.projectsAllDocuments(6).split(' (').first, // the guide says it without a number
        l10n.stockEmptyOrder,
        l10n.projectsKindProject,
        l10n.purchaseBillOrder,
      ];
      expect(_missing(names, _section(language)), isEmpty);
      final purchasing = File('docs/guide/user/05-money.$language.md').readAsLinesSync();
      expect(
        purchasing.where(
          (line) =>
              line.contains('**${l10n.projectsKindProject}**') && line.contains('(help:user.invoicing.projects)'),
        ),
        isNotEmpty,
        reason: 'the guide on purchase orders names the field and leads to the project',
      );
    });

    test('the guides name what a member and a decider press for time on a project ($language)', () {
      final l10n = lookupAppLocalizations(locale);
      final own = [
        l10n.commonStart,
        l10n.devicesUsbStop,
        l10n.memberTimerUnsaved,
        l10n.memberTimerFinish,
        l10n.memberTimerDescribe,
        l10n.memberTimerContinue,
        l10n.memberTimeTasks,
        l10n.biEditorDiscard,
        l10n.memberTimeRecord,
        l10n.projectsKindProject,
        l10n.calendarDay,
        l10n.projectsFieldDuration,
        l10n.projectsStartOptional,
        l10n.memberTimeWork,
        l10n.featureProjectTimeTitle,
        l10n.permRecordProjectTime,
        l10n.memberTimeMine,
        l10n.eventOutcomePending,
        l10n.financesTakeBack,
        l10n.memberTimeReturned,
        l10n.memberTimeCorrect,
        l10n.projectsRemove,
        l10n.quoteStatusAccepted,
      ];
      expect(_missing(own, _section(language, anchor: '<!-- anchor: user.invoicing.project-time -->')), isEmpty);
      final milestones = [
        l10n.featureProjectMilestonesTitle,
        l10n.projectMilestonesTab,
        l10n.projectMilestoneAddFirst,
        l10n.projectMilestoneFieldTitle,
        l10n.projectMilestoneFieldDue,
        l10n.repartitionWizardWeight,
        l10n.projectMilestoneFieldPrice,
        l10n.projectMilestoneAccepts,
        l10n.projectMilestoneAchieve,
        l10n.projectMilestoneAccept,
        l10n.projectMilestoneReview,
        l10n.projectMilestoneExtra,
        l10n.projectMilestoneChoose,
        l10n.projectMilestoneReopen,
        l10n.projectMilestoneArchive,
        l10n.projectMilestoneRestore,
        l10n.projectMilestoneRemove,
      ];
      expect(
        _missing(milestones, _section(language, anchor: '<!-- anchor: user.invoicing.project-milestones -->')),
        isEmpty,
      );
      final report = [
        l10n.projectsTabWork,
        l10n.projectWorkThisWeek,
        l10n.projectWorkAllDates,
        l10n.refFacetPerson,
        l10n.projectMilestoneColumn,
        l10n.myReservationsColumnKind,
        l10n.projectMilestoneColumnState,
        l10n.projectWorkFilters(0),
        l10n.dataReportColumnHours,
        l10n.projectWorkBillableHours,
        l10n.projectWorkNet,
        l10n.projectWorkCost,
        l10n.projectWorkPrint,
        l10n.projectWorkExport,
        l10n.projectWorkInvoiceSelected(0),
        l10n.refFilterClear,
        l10n.invoiceTabToInvoice,
        l10n.permExportData,
        l10n.permManagePurchases,
        l10n.projectsKindTime,
        l10n.biProjectHoursTitle,
        l10n.biProjectMarginTitle,
      ];
      final said = _section(language, anchor: '<!-- anchor: user.invoicing.project-report -->');
      expect(_missing(report, said), isEmpty);
      expect(said, contains('**${l10n.projectWorkByDay}'));
      final project = [l10n.featureProjectTimeTitle, l10n.projectTeamRateSet, l10n.eventOutcomePending];
      expect(_missing(project, _section(language)), isEmpty);
      final request = _section(language, anchor: '<!-- anchor: user.collaborate.accept -->', file: 'user/03-collaborate');
      expect(_missing([l10n.reservationDeleteReasonLabel, l10n.eventReject], request), isEmpty);
      final rule = _section(language, anchor: '<!-- anchor: setup.people.validation -->', file: 'setup/04-people');
      expect(_missing([l10n.eventTypeProjectTime, l10n.settingLabelProjectMemberTimeReview], rule), isEmpty);
    });
  }

  test('French has one verb for closing a project', () {
    final l10n = lookupAppLocalizations(const Locale('fr'));
    final texts = [
      l10n.projectsClose,
      l10n.projectsCloseTitle,
      l10n.projectsClosedNow,
      l10n.projectsClosedOn('1'),
      l10n.projectsOpenWork(1, 0),
      l10n.orderProjectClosed,
    ];
    expect([
      for (final text in texts)
        if (!text.toLowerCase().contains('clôtur')) text,
    ], isEmpty);
  });
}
