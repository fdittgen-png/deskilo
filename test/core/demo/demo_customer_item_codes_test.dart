// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers for a customer's codes as the server does: the same order of meanings, the same refusals, and a code
// that a confirmation froze.
import 'package:deskilo/core/demo/data/demo_customer_item_codes.dart';
import 'package:deskilo/core/demo/data/demo_stock_code_resolver.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_registry.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/scan/sgtin.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/stock/domain/stock_tags.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';
const _lumi = 'customer-lumi';
const _kessler = 'customer-kessler';
const _mugs = CodeArticle(id: 'mugs', name: 'Mugs', unit: 'piece');
const _beans = CodeArticle(id: 'beans', name: 'Beans', unit: 'kg');

/// The Demo's port over two articles and two customers, where only [own] means something of the business.
DemoCustomerItemCodes _port(
  DemoCustomerCodeStore store, {
  Map<String, CodeMeaning> own = const {},
  bool mayConfigure = true,
}) => DemoCustomerItemCodes(
  store,
  mayRead: () => true,
  mayConfigure: () => mayConfigure,
  mayWriteOrders: () => true,
  customerName: (id) => const {_lumi: 'Atelier Lumi', _kessler: 'Kessler Conseil'}[id],
  article: (id) => const {'mugs': _mugs, 'beans': _beans}[id],
  unitsOf: (id) async => id == 'mugs' ? const {'box'} : const {},
  variantsOf: (_) async => const {},
  ownMeaning: (code) async => own[code],
);

/// Saves [code] of [customer] for [item] and gives its id.
Future<String> _save(
  DemoCustomerItemCodes port,
  String code, {
  String customer = _lumi,
  String item = 'mugs',
  CustomerCodeKind kind = CustomerCodeKind.barcode,
  bool preferred = false,
}) async => (await port.save(
  _ws,
  CustomerItemCodeDraft(customerId: customer, itemId: item, code: code, kind: kind, preferred: preferred),
  requestId: 'request-$customer-$item-$code-${kind.name}',
)).id;

/// Matches the refusal of [field] for [reason].
Matcher _refused(String field, CustomerCodeReason reason) => throwsA(
  isA<CustomerCodeRefused>().having((e) => e.field, 'field', field).having((e) => e.reason, 'reason', reason),
);

void main() {
  test('our own meaning of a code comes before the customer\'s', () async {
    final port = _port(
      DemoCustomerCodeStore(),
      own: const {'4711': CodeMeaning(code: '4711', matchedBy: CodeMatch.ownCode, article: _beans)},
    );
    await _save(port, '4711');
    await _save(port, '4712');
    expect((await port.resolve(_ws, _lumi, '4711')).article?.id, 'beans');
    final theirs = await port.resolve(_ws, _lumi, ' 4712 ');
    expect((theirs.article?.id, theirs.matchedBy), ('mugs', CodeMatch.customerCode));
  });

  test('one code of two customers finds each its own article, and nobody else\'s', () async {
    final port = _port(DemoCustomerCodeStore());
    await _save(port, 'A-1');
    await _save(port, 'A-1', customer: _kessler, item: 'beans');
    expect((await port.resolve(_ws, _lumi, 'A-1')).article?.id, 'mugs');
    expect((await port.resolve(_ws, _kessler, 'A-1')).article?.id, 'beans');
    await _save(port, 'A-2');
    expect((await port.resolve(_ws, _kessler, 'A-2')).matchedBy, isNull);
  });

  test('a code that fits two articles names both and chooses none', () async {
    final port = _port(DemoCustomerCodeStore());
    await _save(port, 'DUO');
    await _save(port, 'DUO', item: 'beans', kind: CustomerCodeKind.reference);
    await expectLater(
      port.resolve(_ws, _lumi, 'DUO'),
      throwsA(isA<CustomerCodeAmbiguous>().having((e) => [for (final a in e.articles) a.article.id], 'articles', ['beans', 'mugs'])),
    );
  });

  test('a save is refused for a second same code, a second preferred one, a stale one and a missing right', () async {
    final port = _port(DemoCustomerCodeStore());
    final id = await _save(port, 'P-1', preferred: true);
    await expectLater(_save(port, 'P-1', item: 'beans'), _refused('code', CustomerCodeReason.codeDuplicate));
    await expectLater(_save(port, 'P-2', preferred: true), _refused('preferred', CustomerCodeReason.preferredTwice));
    const stop = CustomerItemCodeDraft.use(active: false);
    await port.save(_ws, stop, codeId: id, expectedRevision: 1, requestId: 'stop');
    await expectLater(
      port.save(_ws, stop, codeId: id, expectedRevision: 1, requestId: 'stop again'),
      throwsA(isA<CustomerCodeStale>()),
    );
    final reader = _port(DemoCustomerCodeStore(), mayConfigure: false);
    await expectLater(_save(reader, 'P-3'), throwsA(isA<CustomerCodesDenied>()));
  });

  test('only the preferred code asks for a code on each unit, judged between the two other refusals', () async {
    final store = DemoCustomerCodeStore();
    final port = _port(store);
    Future<({String id, int revision})> save(String code, {required bool preferred, String item = 'mugs', String? unit}) => port.save(
      _ws,
      CustomerItemCodeDraft(customerId: _lumi, itemId: item, code: code, unit: unit, preferred: preferred, perUnit: true),
      requestId: 'per unit $code $preferred $item',
    );
    await expectLater(save('P-1', preferred: false), _refused('per_unit', CustomerCodeReason.needsPreferred));
    final made = await save('P-1', preferred: true);
    await expectLater(save('P-1', preferred: false, item: 'beans'), _refused('code', CustomerCodeReason.codeDuplicate));
    await expectLater(save('P-2', preferred: true), _refused('preferred', CustomerCodeReason.preferredTwice));

    // the line's own unit comes before the code without one, as on an order
    CustomerItemCode? chosen(String unit) => store.forLine(_lumi, itemId: 'mugs', variantId: null, unit: unit);
    expect((chosen('box')?.code, chosen('box')?.perUnit), ('P-1', true));
    await port.save(
      _ws,
      const CustomerItemCodeDraft(customerId: _lumi, itemId: 'mugs', unit: 'box', code: 'P-BOX', preferred: true),
      requestId: 'box',
    );
    expect((chosen('box')?.code, chosen('box')?.perUnit), ('P-BOX', false));
    expect(chosen('piece')?.code, 'P-1');

    await port.save(_ws, const CustomerItemCodeDraft.use(active: false), codeId: made.id, expectedRevision: 1, requestId: 'stop');
    expect((await port.codes(_ws, customerId: _lumi)).firstWhere((c) => c.id == made.id).perUnit, isTrue, reason: 'left out, it stays');
    expect(chosen('piece'), isNull);
    store.on = () => false;
    expect(chosen('box'), isNull);
  });

  test('the Demo\'s stock says which of our own a code is: the article, its unit, a tag, a tag with our number', () async {
    final config = DemoStockConfigCommands(_ws);
    final ledger = DemoStockLedger(_ws, config);
    final tags = DemoStockTags();
    await tags.bind(_ws, requestId: 'bind', code: '04A1B2C3D4', owner: const TagOwner.item('demo-item-mugs'));
    final stock = DemoStockCodeResolver(_ws, config, DemoStockRegistry(_ws, ledger, config), tags, ledger);
    Future<(String?, String?, String?)> asked(String code) async {
      final found = await stock.article(code);
      return (found?.item?.id, found?.matchedBy, found?.unit?.unit);
    }

    expect(await asked('MUG-001'), ('demo-item-mugs', 'own_code', null));
    expect(await asked('MUG-CARTON'), ('demo-item-mugs', 'unit_code', 'carton'));
    expect(await asked('04:a1:b2:c3:d4'), ('demo-item-mugs', 'tag', null));
    final number = await asked('4006381333931');
    expect(number.$1, isNotNull);
    expect(await asked('04006381333931'), number, reason: 'the same trade number in another length');
    expect(await asked('3034F487B4209C4000000001'), (number.$1, 'sgtin', null));
    expect(await asked('MAIN'), (null, null, null), reason: 'a place is no article');
  });

  test('a radio tag gives the number of the barcode it stands for', () {
    expect(gtinOfSgtin96('3074257BF7194E4000001A85'), '80614141123458');
    expect(gtinOfSgtin96('MUG-001'), isNull);
  });

  test('switched off, every question is refused', () async {
    final port = _port(DemoCustomerCodeStore()..on = () => false);
    await expectLater(port.codes(_ws, customerId: _lumi), throwsA(isA<CustomerCodesOff>()));
    await expectLater(port.resolve(_ws, _lumi, 'A-1'), throwsA(isA<CustomerCodesOff>()));
  });

  test('the Demo\'s own confirmed orders name the codes of Atelier Lumi, frozen, and only for its goods', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    final orders = container.read(customerOrderRepositoryProvider);
    final named = <String>{};
    for (final order in (await orders.orders(demoFirstSpaceId)).orders) {
      final read = await orders.orderById(demoFirstSpaceId, order.id);
      final inForce = read.current;
      if (inForce == null) continue;
      if (read.subjectId != 'demo-customer-lumi') expect(inForce.lineCustomerCodes, isEmpty);
      named.addAll(inForce.lineCustomerCodes.values.map((c) => c.code));
      if (inForce.lineCustomerCodes.isNotEmpty) expect(inForce.customerCodesFrozen, isTrue);
    }
    expect(named, containsAll(['LUMI-CAFE-01', 'LUMI-MUG']));
  });

  test('confirming an order freezes its code: a later change leaves it', () async {
    final store = DemoCustomerCodeStore();
    final port = _port(store);
    final id = await _save(port, 'CUP-1', preferred: true);
    final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 26))..customerCodes = store.ofLines;
    final saved = await orders.saveDraft(
      _ws,
      input: OrderDraftInput(
        subjectId: _lumi,
        lines: const [
          StandaloneLine(
            lineId: 'line-1', description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unitPrice: '9.50',
            supply: 'goods', itemId: 'mugs',
          ),
        ],
        orderedOn: DateTime(2026, 12, 26),
      ),
    );
    String? shown(CustomerOrder o) => o.revisions.last.lineCustomerCodes.values.firstOrNull?.code;
    expect(shown(await orders.orderById(_ws, saved.orderId)), 'CUP-1');
    await orders.confirm(_ws, saved.orderId, revision: saved.revision, version: saved.version);
    await port.save(_ws, const CustomerItemCodeDraft(code: 'CUP-2'), codeId: id, expectedRevision: 1, requestId: 'edit');
    final confirmed = await orders.orderById(_ws, saved.orderId);
    expect(shown(confirmed), 'CUP-1');
    expect(confirmed.revisions.last.customerCodesFrozen, isTrue);
  });
}
