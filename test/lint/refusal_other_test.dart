// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The last branch of a list of refusals stands for a cause the app does not
// know: a reason of a newer server, or no reason at all. A sentence written
// there reads as if the cause were known ("can no longer be ..."), so the
// branch says that it is not: causeUnknown (lib/core/failure/
// problem_report.dart) around the sentence of what did not happen.
//
// The rule reads every switch whose cases name a refusal type. Its branch
// other, unknown, _, default or null may not answer with a text of the app
// (l10n.key) outside causeUnknown. An answer that is null, or that another
// function gives, passes: that function is read where it is written.
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The branches that still answer with a plain text, each with why. The list
/// only shrinks: an entry nothing matches any more fails too.
const _kept = <({String file, String branch, String text, String why})>[
  (
    file: 'lib/core/ui/address_region_field.dart',
    branch: 'RegionRefusal.unknown',
    text: 'addressRegionUnknown',
    why: 'a certain reason: the region is not one of the country',
  ),
  (
    file: 'lib/features/auth/presentation/auth_outcome_text.dart',
    branch: 'AuthRefusal null',
    text: 'authGenericError',
    why: 'one sentence on purpose for every sign-in the server refuses without telling more',
  ),
  (
    file: 'lib/features/kiosk/presentation/screens/kiosk_screen.dart',
    branch: 'ReservationRefusalKind _',
    text: 'workspaceGenericError',
    why: 'the words of place bookings, repaired apart',
  ),
  (
    file: 'lib/features/me/presentation/personal_data_card.dart',
    branch: 'PersonalExportRefused _',
    text: 'meDataPersonalFailed',
    why: 'every refusal has its case: what is left is a home that did not answer, and nothing is written',
  ),
  (
    file: 'lib/features/money/presentation/engagements/direct_engagement_sheet.dart',
    branch: 'CommandRefused _',
    text: 'engagementUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/engagements/engagement_text.dart',
    branch: 'FulfilmentRefusalKind.unknown',
    text: 'engagementRefusedUnknown',
    why: 'a certain reason: the server did not find what was named',
  ),
  (
    file: 'lib/features/money/presentation/engagements/follow_line_button.dart',
    branch: 'CommandRefused _',
    text: 'engagementUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/invoicing/invoice_credit_note_sheet.dart',
    branch: 'CreditNoteRefusal.other',
    text: 'invoiceCreditNoteRefusedOther',
    why: 'the credit note sheet is being changed: repaired with it',
  ),
  (
    file: 'lib/features/money/presentation/orders/order_advance_card.dart',
    branch: 'CommandRefused _',
    text: 'orderUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/orders/order_dates_parts.dart',
    branch: 'CommandRefused _',
    text: 'orderUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/quotes/quote_decision_sheet.dart',
    branch: 'CommandRefused _',
    text: 'quoteUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/screens/customer_order_editor_screen.dart',
    branch: 'CommandRefused _',
    text: 'orderUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/screens/customer_order_screen.dart',
    branch: 'CommandRefused _',
    text: 'orderUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/screens/customer_quote_editor_screen.dart',
    branch: 'CommandRefused _',
    text: 'quoteUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/screens/customer_quote_screen.dart',
    branch: 'CommandRefused _',
    text: 'orderUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/screens/customer_quote_screen.dart',
    branch: 'CommandRefused _',
    text: 'quoteUnreached',
    why: 'the branch of an answer that did not come: the sentence says that it is not known whether it was done',
  ),
  (
    file: 'lib/features/money/presentation/screens/till_board_cashier.dart',
    branch: 'TillBoardAuthorizeRefused _',
    text: 'boardCashierRefusedUncertain',
    why: 'no answer: the sentence sends the person to look at the board',
  ),
  (
    file: 'lib/features/money/presentation/screens/till_board_list.dart',
    branch: 'TillBoardRefused _',
    text: 'devicePairingFailed',
    why: 'every refusal has its case: what is left is a server that did not answer',
  ),
  (
    file: 'lib/features/money/presentation/till_text.dart',
    branch: 'OfflineRefusal _',
    text: 'tillFailed',
    why: 'names no reason; the till keeps its short sentence at the counter',
  ),
  (
    file: 'lib/features/money/presentation/widgets/billing_party_link_texts.dart',
    branch: 'BillingPartyLinkRefusalKind.unknown',
    text: 'businessLinkGone',
    why: 'a certain reason: the server did not find the customer or the link',
  ),
  (
    file: 'lib/features/money/presentation/widgets/board_install_texts.dart',
    branch: 'FirmwarePackageRefused _',
    text: 'boardInstallFailed',
    why: 'a board on a cable, not the server: every known fault has its case',
  ),
  (
    file: 'lib/features/reservations/presentation/widgets/my_reservation_card.dart',
    branch: 'MyReservationsRefused _',
    text: 'myReservationsActionFailed',
    why: 'the words of place bookings, repaired apart',
  ),
  (
    file: 'lib/features/reservations/presentation/widgets/my_reservations_body.dart',
    branch: 'MyReservationsRefused _',
    text: 'myReservationsFailed',
    why: 'the words of place bookings, repaired apart',
  ),
  (
    file: 'lib/features/sessions/presentation/session_refusal_words.dart',
    branch: 'SessionRosterRefusal.unknown',
    text: 'refusalSessionRosterUnknown',
    why: 'a certain reason: the server did not find the session or the place',
  ),
  (
    file: 'lib/features/sessions/presentation/session_room_refusal_words.dart',
    branch: 'SessionRoomRefusalReason.unknown',
    text: 'refusalSessionRoomReserveUnknown',
    why: 'a certain reason: the server did not find the room or the reservation',
  ),
];

/// A type that says why something was refused.
final _refusalType = RegExp('Refus|Reject');

/// The names a refusal type gives the cause it does not know.
const _unknownNames = {'other', 'unknown'};

/// The names under which the app's texts are read.
const _textSources = {'l10n', 'l', 'strings'};

/// A plain [text] (its key) in the last [branch] of a list of refusals.
typedef PlainText = ({String branch, String text, int line});

/// The plain texts in the last branches of the refusal lists of [source].
List<PlainText> plainTextsOfUnknownCauses(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final found = <PlainText>[];
  unit.accept(_RefusalSwitches((branch, text) => found.add((
    branch: branch,
    text: text.name,
    line: unit.lineInfo.getLocation(text.offset).lineNumber,
  ))));
  return found;
}

/// Visits every switch and hands on what its last branch says.
class _RefusalSwitches extends RecursiveAstVisitor<void> {
  _RefusalSwitches(this.report);

  final void Function(String branch, ({String name, int offset}) text) report;

  @override
  void visitSwitchExpression(SwitchExpression node) {
    _read([for (final c in node.cases) (patterns: [c.guardedPattern], body: [c.expression])]);
    super.visitSwitchExpression(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    final arms = <_Arm>[];
    var waiting = <GuardedPattern?>[];
    for (final member in node.members) {
      waiting.add(member is SwitchPatternCase ? member.guardedPattern : null);
      // a member without statements shares the body of the next one
      if (member.statements.isEmpty) continue;
      arms.add((patterns: waiting, body: member.statements));
      waiting = [];
    }
    _read(arms);
    super.visitSwitchStatement(node);
  }

  void _read(List<_Arm> arms) {
    final type = _refusalTypeOf(arms);
    if (type == null) return;
    for (final arm in arms) {
      final branch = _unknownBranch(arm.patterns, type);
      if (branch == null) continue;
      final texts = _PlainTexts();
      for (final node in arm.body) {
        node.accept(texts);
      }
      for (final text in texts.found) {
        report(branch, text);
      }
    }
  }
}

/// The patterns that lead to one body; a null pattern is default.
typedef _Arm = ({List<GuardedPattern?> patterns, List<AstNode> body});

/// The first refusal type the patterns of [arms] name, or null.
String? _refusalTypeOf(List<_Arm> arms) {
  final names = _TypeNames();
  for (final arm in arms) {
    for (final pattern in arm.patterns) {
      pattern?.pattern.accept(names);
    }
  }
  return names.found.where(_refusalType.hasMatch).firstOrNull;
}

/// The one of [patterns] that takes a cause without a name, as the list of
/// exceptions writes it; null for a branch of certain reasons. A pattern
/// with a condition of its own (when ...) is a certain reason.
String? _unknownBranch(List<GuardedPattern?> patterns, String type) {
  for (final guarded in patterns) {
    if (guarded == null) return '$type default';
    if (guarded.whenClause != null) continue;
    for (final p in _alternatives(guarded.pattern)) {
      switch (p) {
        case WildcardPattern():
          return '$type _';
        case ConstantPattern(expression: NullLiteral()):
          return '$type null';
        case ConstantPattern(expression: PrefixedIdentifier(:final prefix, :final identifier))
            when _refusalType.hasMatch(prefix.name) && _unknownNames.contains(identifier.name):
          return '${prefix.name}.${identifier.name}';
        default:
      }
    }
  }
  return null;
}

/// The patterns joined by || in [pattern].
Iterable<DartPattern> _alternatives(DartPattern pattern) sync* {
  switch (pattern) {
    case LogicalOrPattern(:final leftOperand, :final rightOperand):
      yield* _alternatives(leftOperand);
      yield* _alternatives(rightOperand);
    case ParenthesizedPattern(:final pattern):
      yield* _alternatives(pattern);
    default:
      yield pattern;
  }
}

/// The types a pattern names: of a constant (X.a) and of an object (X()).
class _TypeNames extends RecursiveAstVisitor<void> {
  final found = <String>[];

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    found.add(node.prefix.name);
  }

  @override
  void visitNamedType(NamedType node) {
    found.add(node.name.lexeme);
    super.visitNamedType(node);
  }
}

/// The app's texts in a body that stand outside causeUnknown. A switch over
/// refusals inside the body is read on its own.
class _PlainTexts extends RecursiveAstVisitor<void> {
  final found = <({String name, int offset})>[];

  @override
  void visitSwitchExpression(SwitchExpression node) {
    final arms = [for (final c in node.cases) (patterns: [c.guardedPattern], body: <AstNode>[c.expression])];
    if (_refusalTypeOf(arms) == null) super.visitSwitchExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'causeUnknown') return;
    if (node.target case final target? when _isTextSource(target)) {
      // the values put into the text are part of it
      found.add((name: node.methodName.name, offset: node.offset));
      return;
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (_isTextSource(node.prefix)) found.add((name: node.identifier.name, offset: node.offset));
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.target case final target? when _isTextSource(target)) {
      found.add((name: node.propertyName.name, offset: node.offset));
      return;
    }
    super.visitPropertyAccess(node);
  }

  bool _isTextSource(Expression e) => switch (e) {
    SimpleIdentifier(:final name) => _textSources.contains(name),
    PrefixedIdentifier(:final identifier) => _textSources.contains(identifier.name),
    PropertyAccess(:final propertyName) => _textSources.contains(propertyName.name),
    _ => false,
  };
}

void main() {
  /// The keys found in a function whose body is [body].
  List<String> keys(String body) =>
      [for (final t in plainTextsOfUnknownCauses('String f(l10n, r) => $body;')) t.text];

  group('the finder, on small sources', () {
    test('a plain text in other, unknown, _, default or null is found', () {
      expect(keys('switch (r) { PayRefusal.gone => l10n.gone, PayRefusal.other => l10n.failed }'), ['failed']);
      expect(keys('switch (r) { PayRefusal.gone => l10n.gone, PayRefusal.unknown => l10n.failed(r.name) }'), ['failed']);
      expect(keys('switch (r) { PayRefused(reason: 1) => l10n.gone, _ => context.l10n.failed }'), ['failed']);
      expect(keys('switch (r) { PayRejection.gone => l10n.gone, null => known(r) ?? l10n.failed }'), ['failed']);
      final statement = plainTextsOfUnknownCauses('''
void f(l10n, r) {
  switch (r) {
    case PayRefusal.gone:
      show(l10n.gone);
    case PayRefusal.other:
    default:
      show(l10n.failed);
  }
}
''');
      expect(statement, [(branch: 'PayRefusal.other', text: 'failed', line: 7)]);
    });

    test('a branch over several lines and a combined branch are found', () {
      expect(
        keys('''switch (r) {
          PayRefusal.gone => l10n.gone,
          PayRefusal.late ||
          PayRefusal.other =>
            l10n
                .failed,
        }'''),
        ['failed'],
      );
      expect(keys('switch (r) { PayRefusal.other when r.late => l10n.late, PayRefusal.gone || _ => l10n.failed }'), ['failed']);
    });

    test('causeUnknown, a null answer and the answer of another function pass', () {
      expect(keys('switch (r) { PayRefusal.gone => l10n.gone, PayRefusal.other => causeUnknown(l10n, l10n.failed) }'), isEmpty);
      expect(keys('switch (r) { PayRefusal.gone => l10n.gone, _ => null }'), isEmpty);
      expect(keys('switch (r) { PayRefusal.gone => l10n.gone, _ => otherWords(l10n, r) }'), isEmpty);
    });

    test('a certain reason keeps its text, and so does a switch over something else', () {
      expect(keys('switch (r) { PayRefusal.unknownGrant => l10n.gone, PayRefusal.otherMonth => l10n.month }'), isEmpty);
      expect(keys('switch (r) { Unit.day => l10n.day, _ => l10n.hours }'), isEmpty);
    });

    test('a list of refusals inside the last branch of another is read once', () {
      expect(
        keys('switch (r) { PayRefusal.gone => l10n.gone, _ => switch (r) { TillRefusal.shut => l10n.shut, _ => l10n.failed } }'),
        ['failed'],
      );
    });
  });

  test('the last branch of a list of refusals says that the cause is not known', () {
    final found = <String, int>{};
    for (final file in handWrittenDartFiles('lib')) {
      final source = file.readAsStringSync();
      if (!source.contains(_refusalType)) continue;
      final path = file.path.replaceAll('\\', '/');
      for (final t in plainTextsOfUnknownCauses(source)) {
        found['$path: ${t.branch}: ${t.text}'] = t.line;
      }
    }
    final kept = {for (final k in _kept) '${k.file}: ${k.branch}: ${k.text}'};
    final plain = [for (final MapEntry(:key, :value) in found.entries) if (!kept.contains(key)) '$key (line $value)']..sort();
    expect(
      plain,
      isEmpty,
      reason: 'the cause is not known there: causeUnknown(l10n, <what did not happen>) '
          '(lib/core/failure/problem_report.dart); a text that states a reason belongs to the case that has it:\n'
          '${plain.join('\n')}',
    );
    expect(kept.where((k) => !found.containsKey(k)), isEmpty, reason: 'repaired or gone: drop its entry from _kept');
    expect([for (final k in _kept) if (k.why.trim().isEmpty) k.file], isEmpty, reason: 'every entry says why');
  });
}
