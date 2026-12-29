// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Before a function is switched off the app says how many of its records stay stored. The database knows the tables
// (feature_record_sources); this holds its list against the functions of the app: a new function names its table there, or
// says below why it has none, so that nobody loses sight of records because a line was forgotten.
import 'package:deskilo/features/workspace/domain/feature_records.dart';
import 'package:deskilo/features/workspace/domain/workspace_export_sources.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import 'export_schema.dart';
import 'lint_sources.dart';

/// The functions without records of their own, by the reason. Those whose records are left out of the export stand in the
/// app itself (featuresWithUncountedRecords), because the question before the switch names them.
const Map<String, Set<String>> _withoutRecords = {
  'the chosen date of a test business: one mark that stays, and no record a person would look for': {'systemDate'},
  'shows, sorts or finds records of another function': {
    'calendarTab', 'eventsTab', 'moneyTab', 'seriesBooking', 'bookForOthers', 'adminLevelAssign', 'levelBooking',
    'meetingRooms', 'parking', 'membersDirectory', 'memberReports', 'notificationGrouping', 'calendarHub',
    'calendarViews', 'calendarValidations', 'decisionSurface', 'workspaceOverview', 'capacityKpi', 'biReportDesigner',
    'purchaseAnalytics', 'accountingBook', 'financeFaces', 'settlementFold', 'invoiceSettlement', 'invoiceJourney',
    'workspaceStatus', 'seatDayTimeline', 'memberPage', 'memberOrigin', 'businessesSummary', 'useCatalogue',
    'availabilitySearch', 'quickSearch', 'usageReport', 'vatReport', 'stockExpiryReport', 'foreignCurrencyPurchases',
    'recapitulativeStatement', 'inputVat', 'subscriptionInvoices', 'usageInvoices', 'supplyExpenses',
    'deliveryCharges', 'promotions', 'counterTagSales', 'counterStockOnKeys', 'stockScanning', 'stockTagReads',
    'planMemberPhotos', 'kioskMemberPhotos', 'mainActivitiesOrder', 'deletionRequests',
  },
  'a setting, a right or a list of choices: kept too, but nobody counts settings': {
    'accountingExportProfiles', 'vatFilingProfiles', 'accessorySupplements', 'adminInvoicing', 'adminSeatBlocking',
    'coOwner', 'workingHours', 'invoiceAddressWindow', 'roleManagement', 'roleAssignment', 'customRoles',
    'vatManagement', 'vatGroups', 'vatRateHistory', 'vatCounterparty', 'salesTax', 'supplyClassification',
    'bookingPolicies', 'bookingGate', 'workspaceVocabulary', 'publicListings', 'workspaceBranding',
    'recordingPrivacy', 'captureProtection', 'configurableSettings', 'regionalFormats', 'uniqueMonograms',
    'expenseCategories', 'validationScopes', 'validationChain', 'numberSequences', 'multiSite', 'memberPaymentTerms',
    'paymentTermProfiles', 'serviceCategories', 'singleRoomLevelNames', 'publicHolidays', 'holidayImport',
    'organisation', 'personalInfo', 'stockReorder', 'stockItemGroups', 'unitsOfMeasure', 'counterTillLayout',
    'tillCategories', 'counterCashReasons', 'stockCountReasons', 'planDecor',
  },
  'a way to send, print, read in or hand over what is recorded elsewhere': {
    'pdfExport', 'dataExport', 'dataReport', 'invoicePdfTemplate', 'reportDesigner', 'reportDesignExchange',
    'reportLayouts', 'reportTexts', 'letterStandard', 'stockLabels', 'counterReceiptPrinter', 'calendarFileExport',
    'invoiceEmail', 'reminderEmail', 'paymentReminders', 'einvoiceCustomerDelivery', 'pushNotifications',
    'whatsappIntegration', 'sessionNotices', 'messageForwarding', 'messageMentions', 'richMessageRefs',
    'memberDataExport', 'configurationTransfer',
  },
  'a connection or a device, whose state is no record of the business': {
    'onlinePayments', 'accountingConnectors', 'mtdSubmission', 'viesVerification', 'mcpAccess', 'webMcp', 'kioskMode',
    'kioskEnrolment', 'nfcBadges', 'qrBadges', 'nfcSeatTags', 'spaceQrCodes', 'badgeSignIn',
    'counterEmbeddedTerminal', 'counterTseDe', 'counterIscaFr', 'environmentPairs', 'deployments',
    'businessesOnOtherServers',
    'memberEnvironments',
  },
  'how the app looks or guides, nothing is written with it': {
    'messageGestures', 'memberAccountMenu', 'memberGettingStarted', 'taskRecorder', 'personalShell', 'setupGuide',
    'instanceWizard', 'invoicingWizard', 'expenseRepartitionWizard', 'navigationStyle', 'demoMode', 'formHelpHints',
    'uiAnimations', 'performanceTraces', 'planObjectDelete', 'workspaceLibrary',
  },
  'written by the server by itself, not by people': {
    'autoCheckInOut', 'usageRecords', 'dataAccessLog',
  },
};

/// One line of the list in the database: a function, the table of its records and the word for the rows that are its own.
typedef _Source = ({String feature, String table, String? rows});

/// The lines of feature_record_sources, as the database has the function.
List<_Source> _sources() {
  final sql = sqlFiles('supabase/schema/functions')
      .singleWhere((f) => f.path.endsWith('/feature_record_sources.sql'))
      .readAsStringSync();
  return [
    for (final m in RegExp(r"\('(\w+)', '(\w+)', (?:'(\w+)'|null)\)").allMatches(sql))
      (feature: m.group(1)!, table: m.group(2)!, rows: m.group(3)),
  ];
}

void main() {
  final sources = _sources();
  final counted = {for (final s in sources) s.feature};
  final reasoned = [
    for (final group in _withoutRecords.values) ...group,
    for (final feature in featuresWithUncountedRecords) feature.dbKey,
  ];

  test('every function has its records counted or says why it has none', () {
    expect(sources, isNotEmpty);
    final all = {for (final feature in WorkspaceFeature.values) feature.dbKey};
    expect(
      all.difference({...counted, ...reasoned}),
      isEmpty,
      reason:
          'name the table of its records in feature_record_sources (a migration restates it), or the reason in '
          '_withoutRecords of this test',
    );
    expect({...counted, ...reasoned}.difference(all), isEmpty, reason: 'no function of the app');
    expect(counted.intersection(reasoned.toSet()), isEmpty, reason: 'counted, and said to have none');
    expect(reasoned.length, reasoned.toSet().length, reason: 'a function has one reason');
  });

  test('the app asks about the functions the database counts, and about no other', () {
    expect({for (final feature in featuresWithRecords) feature.dbKey}, counted);
  });

  test('every table is one of the business and in its export', () {
    final tables = replaySchema();
    final exported = {for (final source in workspaceExportSources) source.table};
    expect([
      for (final s in sources)
        if (tables[s.table] == null)
          '${s.table} does not exist'
        else if (!tables[s.table]!.columns.contains('workspace_id'))
          '${s.table} has no workspace_id'
        else if (!exported.contains(s.table))
          '${s.table} is not in the export',
    ], isEmpty);
  });

  test('a table that several functions share says which rows belong to each', () {
    final byTable = <String, List<_Source>>{};
    for (final s in sources) {
      (byTable[s.table] ??= []).add(s);
    }
    expect([
      for (final MapEntry(key: table, value: lines) in byTable.entries)
        if (lines.length > 1 && (lines.any((l) => l.rows == null) || {for (final l in lines) l.rows}.length < lines.length))
          table,
    ], isEmpty);
  });
}
