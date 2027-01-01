// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1582 — the responsive / accessibility matrix, NAMED rather than
// sampled.
//
// `responsive_matrix_test.dart` and `screen_guidelines_test.dart` each
// carried their own map of screens — representative slices, and a slice
// has one property that makes it untrustworthy as evidence: a screen
// that is NOT measured is indistinguishable from a screen nobody has
// thought about. Absence reads as coverage.
//
// So the matrix is declared here, once. Every row names every axis —
// MEASURED, or one line saying why not, with the issue and the date.
// There is no third possibility: [MatrixRow] refuses to be built with
// an axis that is neither, and `matrix_coverage_test.dart` re-checks
// that from outside and ratchets the count. The axes are the six #1339
// scoped and did not deliver.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/records_desk.dart' show RecordsDesk;
import '../helpers/screens/accessories_screen.dart' show pumpAccessories;
import '../helpers/screens/calendar_hub.dart' as calendar;
import '../helpers/screens/directory_screen.dart'
    show pumpDirectory, seedDirectory;
import '../helpers/screens/events.dart' show pumpEvents;
import '../helpers/screens/features.dart' show pumpFeatures;
import '../helpers/screens/invoices.dart' show pumpInvoices;
import '../helpers/screens/level_canvas.dart' show pumpCanvas;
import '../helpers/screens/me_rows.dart'
    show pumpMeHome, pumpMeInvoices, pumpMeToPay;
import '../helpers/screens/members_screen.dart' show pumpMembers;
import '../helpers/screens/money_faces.dart' show pumpFaces;
import '../helpers/screens/onboarding_layout.dart' show pumpOnboardingLayout;
import '../helpers/screens/records_desks.dart';
import '../helpers/screens/reserve_hub.dart' show pumpHub;
import '../helpers/screens/settings_sections.dart' show pumpSettingsAs;
import '../helpers/screens/signin.dart' show pumpSignIn;
import '../helpers/screens/validation_settings.dart'
    show pumpValidationSettings;
import '../helpers/screens/workspace_settings_screen.dart' show pumpWorkspaceSettings;

/// The nine conditions the product claims to support: 360 dp (the phone
/// most members hold), a wide web/tablet surface, twice the text size,
/// Tab traversal, Flutter's WCAG guidelines (tap targets, labels,
/// contrast as rendered), the same final state with motion off, (#4022) the
/// same guidelines in the dark theme, (#2601) the screen narrowed to a
/// phone in each of the other four languages, and (#5831) a desk of records
/// with the longest it has to hold at 320 to 1280 px, text at 100 and 200 %,
/// in German and French: nothing that is read whole is broken or cut.
/// `test/i18n/screen_locales_test.dart` walks [locales]; it is the only
/// list of those screens now, so a screen is added once, here.
enum MatrixAxis {
  narrow,
  wide,
  largeText,
  keyboard,
  semantics,
  reducedMotion,
  dark,
  locales,
  records,
}

/// A screen pump for the locale axis: it takes the viewport its own helper
/// chooses (the helper builds every row); the walker narrows it afterwards.
typedef ScreenPump = Future<void> Function(WidgetTester tester);

const _noRecords = 'no desk of records of its own; the list of those that are '
    'walked: #5831 (2027-01-01)';

const _noLocaleWalk = 'not walked in the other four languages yet, an open '
    'gap rather than a claim — #2601 (2026-10-15)';

/// A screen pump that honours the viewport it is handed.
typedef SizedPump = Future<void> Function(WidgetTester tester, Size size);

/// One screen and what is measured about it.
class MatrixRow {
  MatrixRow(
    this.screen, {
    this.pump,
    this.localePump,
    this.records,
    Set<MatrixAxis> axes = const {},
    Map<MatrixAxis, String> gaps = const {},
  })  : _axes = axes,
        _gaps = gaps,
        assert(
          MatrixAxis.values
              .where((a) => a != MatrixAxis.locales && a != MatrixAxis.records)
              .every((a) => axes.contains(a) ^ gaps.containsKey(a)),
          '$screen: every axis is measured or carries a reason, never both '
          'and never neither',
        ),
        assert(
          !axes.contains(MatrixAxis.locales) &&
              !gaps.containsKey(MatrixAxis.locales),
          '$screen: the locale axis is declared by [localePump], not by hand',
        ),
        assert(
          !axes.contains(MatrixAxis.records) &&
              !gaps.containsKey(MatrixAxis.records),
          '$screen: the records axis is declared by [records], not by hand',
        );

  /// A desk of records of which only its table is walked so far.
  MatrixRow.recordsDesk(String screen, RecordsDesk<Object?> records)
      : this(
          screen,
          records: records,
          gaps: {
            for (final axis in _all) axis: 'only what its table keeps whole is walked so far: #5831 (2027-01-01)',
          },
        );

  /// The screen's name, as it appears in a failure.
  final String screen;

  /// How to build it at a given size. Null when nothing is measured.
  final SizedPump? pump;

  /// How to build it for the locale axis. Null: the axis is an open gap.
  final ScreenPump? localePump;

  /// The screen as a desk of records, with the longest it has to hold. Null:
  /// it has none.
  final RecordsDesk<Object?>? records;

  final Set<MatrixAxis> _axes;
  final Map<MatrixAxis, String> _gaps;

  /// The axes asserted for this screen, and why each other one is not. The
  /// locale axis follows [localePump] and the records axis [records]:
  /// measured when there is one, a dated gap when there is not, so no row can
  /// omit it silently.
  Set<MatrixAxis> get axes => {
        ..._axes,
        if (localePump != null) MatrixAxis.locales,
        if (records != null) MatrixAxis.records,
      };
  Map<MatrixAxis, String> get gaps => {
        ..._gaps,
        if (localePump == null) MatrixAxis.locales: _noLocaleWalk,
        if (records == null) MatrixAxis.records: _noRecords,
      };

  bool covers(MatrixAxis axis) => axes.contains(axis);

  /// This row with [localePump], the locale axis it walks (#4022).
  MatrixRow withLocalePump(ScreenPump localePump) => MatrixRow(
        screen,
        pump: pump,
        localePump: localePump,
        records: records,
        axes: _axes,
        gaps: _gaps,
      );
}

/// Every axis — the default for a screen whose helper honours a size.
const _all = {
  MatrixAxis.narrow,
  MatrixAxis.wide,
  MatrixAxis.largeText,
  MatrixAxis.keyboard,
  MatrixAxis.semantics,
  MatrixAxis.reducedMotion,
  MatrixAxis.dark,
};

/// Wrap a pump that sets no viewport of its own.
SizedPump _sized(Future<void> Function(WidgetTester tester) pump) =>
    (tester, size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester);
    };

/// The viewport a row without a `localePump` of its own is built at for the
/// locale axis: roomy, so every row is built; the walker narrows it to a phone.
const _localeSize = Size(800, 1600);

/// THE MATRIX. Rows may be added; a row may not quietly lose an axis.
/// A screen that belongs here and is missing is the failure mode this
/// file exists to stop, so a row with six gaps and six reasons is a
/// better pull request than leaving the screen out.
final List<MatrixRow> kMatrix = [
  for (final row in _rows)
    // #4022 — a row with a pump and no locale pump of its own walks the
    // locale axis through its pump at [_localeSize].
    if (row.localePump == null && row.pump != null)
      row.withLocalePump((t) => row.pump!(t, _localeSize))
    else
      row,
];

final List<MatrixRow> _rows = [
  MatrixRow('Create workspace',
      pump: (t, size) => pumpOnboardingLayout(t, size: size), axes: _all),
  MatrixRow('Reserve hub',
      localePump: pumpHub,
      pump: (t, size) => pumpHub(t, size: size), axes: _all),
  MatrixRow('Money faces',
      localePump: pumpFaces,
      pump: (t, size) => pumpFaces(t, size: size), axes: _all),
  MatrixRow('Invoices',
      localePump: pumpInvoices,
      pump: (t, size) => pumpInvoices(t, size: size), axes: _all),
  MatrixRow('Validation rules',
      localePump: pumpValidationSettings,
      pump: (t, size) => pumpValidationSettings(t, size: size), axes: _all),
  MatrixRow('Features',
      localePump: pumpFeatures,
      pump: (t, size) => pumpFeatures(t, size: size), axes: _all),
  // #1327 — the view the screen opens on.
  MatrixRow('Process overview',
      localePump: (t) => pumpFeatures(t, switches: false),
      pump: (t, size) => pumpFeatures(t, size: size, switches: false),
      axes: _all),
  MatrixRow('Accessories',
      localePump: pumpAccessories,
      pump: (t, size) => pumpAccessories(t, size: size), axes: _all),
  MatrixRow('Alerts',
      localePump: pumpEvents, pump: _sized(pumpEvents), axes: _all),
  // #1582 — two screens the slice never named. Both helpers already
  // take a size; nothing but the list was missing.
  MatrixRow('Sign in',
      pump: (t, size) => pumpSignIn(t, size: size), axes: _all),
  // The calendar hub drives the shell, so its row exercises SHARED
  // surfaces the route passes through rather than the calendar. It
  // opened with three gaps, and #1583 closed them: two of the three
  // named surfaces could be handed less width than they need (the help
  // hint's tip chevrons, the reserve view menu's label) and the canvas
  // scrollbar asserted on a negative track, all three now fixed — and
  // `pumpHub` was reading `size` as PHYSICAL pixels at a ratio of 3,
  // so this row had been measuring 120 dp, not the 360 it names.
  MatrixRow('Calendar hub',
      pump: (t, size) => calendar.pumpHub(t, size: size), axes: _all),
  MatrixRow('Level canvas',
      localePump: pumpCanvas,
      pump: _sized(pumpCanvas),
      axes: const {
        MatrixAxis.narrow,
        MatrixAxis.wide,
        MatrixAxis.largeText,
        MatrixAxis.semantics,
        MatrixAxis.reducedMotion,
        MatrixAxis.dark,
      },
      gaps: const {
        MatrixAxis.keyboard: 'the canvas is a painter with no focusable '
            'control of its own; keyboard placement is #1582 follow-up '
            '(2026-09-20)',
      }),
  // #1974: measure the actual pilot administration forms at the requested
  // viewport. The redesigned settings distinguish personal and workspace
  // tasks; both scopes and the reports destination need their own row.
  MatrixRow('Members',
      records: membersDesk,
      pump: (t, size) async {
        // A records table reads its saved columns from the preferences.
        SharedPreferences.setMockInitialValues({});
        await pumpMembers(t, size: size, byRoute: true);
      },
      axes: _all),
  MatrixRow('Settings',
      pump: (t, size) => pumpSettingsAs(t, isAdmin: true, isOwner: true, size: size), axes: _all),
  MatrixRow('Workspace administration',
      pump: (t, size) => pumpSettingsAs(t, isAdmin: true, isOwner: true, manage: true, size: size), axes: _all),
  MatrixRow('Workspace settings',
      pump: (t, size) async { await pumpWorkspaceSettings(t, expand: false, size: size, byRoute: true); }, axes: _all),
  MatrixRow('Workspace reports',
      pump: (t, size) async { await pumpWorkspaceSettings(t, reports: true, size: size, byRoute: true); }, axes: _all),
  // #4022 — the directory's own pump takes no size and needs a seeded
  // repository per case: the row seeds it and sets the viewport itself.
  MatrixRow('Member directory',
      pump: (t, size) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final seeded = seedDirectory();
        await pumpDirectory(
          t,
          workspace: seeded.workspace,
          reservations: seeded.reservations,
          floorPlan: seeded.floorPlan,
          profile: seeded.profile,
          byRoute: true,
        );
      },
      axes: _all),
  // #4022 — Me: the home, what is still to pay and the paid invoices.
  MatrixRow('Me › Home', pump: pumpMeHome, axes: _all),
  MatrixRow('Me › To pay', pump: pumpMeToPay, axes: _all),
  MatrixRow('Me › Invoices', pump: pumpMeInvoices, axes: _all),
  // #5831 — the desks of records, one row each.
  MatrixRow.recordsDesk('Invoice register', invoiceRegisterDesk),
  MatrixRow.recordsDesk('Invoicing › Invoices', invoicingDesk),
  MatrixRow.recordsDesk('Invoicing › Customers', invoicingCustomersDesk),
  MatrixRow.recordsDesk('Purchases', purchasesDesk),
  MatrixRow.recordsDesk('Purchase orders', purchaseOrdersDesk),
  MatrixRow.recordsDesk('Purchase approvals', purchaseApprovalsDesk),
  MatrixRow.recordsDesk('Sales orders', salesOrdersDesk),
  MatrixRow.recordsDesk('Sales orders › Left to deliver', orderBacklogDesk),
  MatrixRow.recordsDesk('Quotes', quotesDesk),
  MatrixRow.recordsDesk('Suppliers', suppliersDesk),
];

/// Rows whose [axis] is asserted somewhere in this folder.
Iterable<MatrixRow> matrixRowsFor(MatrixAxis axis) =>
    kMatrix.where((row) => row.covers(axis));
