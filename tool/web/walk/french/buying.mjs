// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: what the business buys, the rent and the goods, and what then lies in its stock. The amounts come from
// french_month.mjs, never from the app.
import { amountText, centsIn } from '../../app_driver.mjs';
import { BILLS, totalsOf } from '../french_month.mjs';
import { fixedWords } from '../guard.mjs';
import { addItem, addSupplier, approveBill, findFeature, money, open, orderItem, startOrder, startOver } from '../ways.mjs';
import { GOODS, typedAmount } from './sales.mjs';

/** The number on the paper of each bill; the bank names it when the bill is paid. */
export const REFERENCES = { B0: 'LOYER-2027-02', B1: 'QUAI-1041', B2: 'QUAI-1057', B3: 'QUAI-1063', B3c: 'QUAI-AV-07', B4: 'QUAI-1071' };

/**
 * How much of a book the credit for the price of B3 is typed as. The form for a supplier's credit note takes a quantity of
 * goods and no amount (lib/features/money/domain/supplier_credit_note.dart, byAmount), so a credit for the price alone has
 * no way of its own there. 0.385 of a book at 13.00 is the 5.28 of the paper; docs/testing/FRENCH_MONTH.md names it.
 */
export const PRICE_CREDIT = '0,385';

/** The lines of the bill [key] as they are ordered: "10 books at 12.00" is ten of the item book. */
export const orderOf = (key) => BILLS[key].lines.map(([what]) => {
  const [, quantity, kind] = /^(\d+) (book|mug)s? at/.exec(what);
  return { item: GOODS[kind], quantity };
});

/** What the order for the bill [key] comes to with its VAT: the goods at their usual cost, whatever the bill then charges. */
export const orderedOf = (key) => totalsOf({
  lines: orderOf(key).map(({ item, quantity }, i) => [item.name, 'goods', BILLS[key].lines[i][2], quantity * item.cost]),
}).gross;

/** Switches on what buying, the stock and the bank need; what the business began with is on already and is left so. */
export async function openForGoods(owner, t) {
  const needed = ['featureBankImportTitle', 'featurePurchaseOrdersTitle', 'featureStockManagementTitle', 'featureStockReceivingTitle'];
  for (const title of needed.map((key) => t(key))) {
    await owner.step('has "' + title + '" switched on', async (app) => {
      await findFeature(app, t, title);
      await app.tap(t('recordsMoreActions'), { beside: title });
      await app.idle();
      if (await app.has(t('processSwitchOn'))) await app.tap(t('processSwitchOn'));
      else await app.press('Escape');
      await app.idle();
    });
  }
}

/** Opens the bill [key] by the words [shown], compares its total with the paper, sends it for approval and approves it. [held] is what the bill was to charge before VAT where it is to be held. */
async function approve(owner, t, key, shown, held) {
  await owner.step('opens the bill ' + key, async (app) => {
    await app.tap(shown);
    await app.see(t('purchasesSubmitAction'));
  });
  await owner.expectAmount(t('labelWithValue', { label: t('purchasesTotal'), value: '' }).trim(), totalsOf(BILLS[key]).gross);
  await approveBill(owner, t);
  if (held) {
    await owner.step('sees that ' + key + ' is held, and why', async (app) => {
      await app.see(t('billStateHeldBecause', { expected: money(held, t.language) }));
    });
  }
  await startOver(owner, t); // the bill lies open over the menu
}

/** 1 February: the rent B0, typed by hand with the VAT the landlord charges, and approved. */
export async function recordRent(owner, t) {
  const { who } = BILLS.B0;
  const { vat, gross } = totalsOf(BILLS.B0);
  await addSupplier(owner, t, who);
  await owner.step('types the bill for the rent', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
    await app.tap(t('purchaseEntryAdd'));
    await app.tap(t('purchaseEntryUnpaid'));
    await app.choose(t('purchaseBillOptional', { label: t('purchasesSupplier') }), who);
    await app.fill(t('purchasesReference'), REFERENCES.B0);
    await app.fill(t('purchasesGross'), typedAmount(gross));
    await app.choose(t('expenseVatRate'), 'Standard 20 %');
  });
  // the form works the VAT out of the total: "TVA 20 % · 100,00 € · déductible 100,00 €"
  await owner.expectAmount(t('purchaseBillVatLine').split('{tax}')[1].split('{deductible}')[0].trim(), vat);
  await owner.step('saves the bill for the rent', async (app) => {
    await app.tap(t('purchaseBillMore'));
    await app.fill(t('purchasesDescription'), 'Loyer, février 2027');
    await app.tap(t('purchasesSave'));
    await app.see(t('purchaseEntryAdd')); // the open form hides the page under it
    await app.see(money(gross, t.language));
  });
  await approve(owner, t, 'B0', who);
}

/** 2 February: the two items of the stock and the supplier they come from. */
export async function addGoods(owner, t) {
  for (const item of Object.values(GOODS)) await addItem(owner, t, item);
  await addSupplier(owner, t, BILLS.B1.who);
}

/**
 * Orders what the bill [key] charges at its usual cost, receives it, records the bill from the order and approves it. With
 * [held] the bill charges another price than its order: its amount is typed, and it is held instead of being payable.
 */
export async function buyGoods(owner, t, key, { held = false } = {}) {
  await owner.step('starts the order for ' + key, async (app) => {
    await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
    await startOrder(app, t, BILLS[key].who);
  });
  for (const [i, { item, quantity }] of orderOf(key).entries()) {
    await owner.step('orders ' + quantity + ' of "' + item.name + '"', async (app) => {
      await orderItem(app, t, i, item, quantity);
      await app.fill(t('purchaseOrderColumnPrice'), typedAmount(item.cost), { nth: -1 });
    });
  }
  await owner.step('saves the order ' + key + ' and marks it as sent', async (app) => {
    await app.tap(t('purchaseOrderSaveSent'));
    await app.see(t('purchaseOrderReceive'));
    await app.see(money(orderedOf(key), t.language));
  });
  await owner.step('receives the goods of ' + key, async (app) => {
    await app.tap(t('purchaseOrderReceive'));
    await app.tap(t('purchaseOrderReceiveSubmit'));
    await app.see(t('bankOutRecordBill'));
  });
  await owner.step('records the bill ' + key + ' from its order', async (app) => {
    await app.tap(t('bankOutRecordBill'));
    await app.fill(t('purchasesReference'), REFERENCES[key]);
    if (held) await app.fill(t('purchasesGross'), typedAmount(totalsOf(BILLS[key]).gross));
    await app.tap(t('purchasesSave'));
    await app.see(t('purchaseOrderStateReceived')); // the open form hides the order under it
  });
  const ordered = orderOf(key).reduce((all, { item, quantity }) => all + quantity * item.cost, 0);
  await approve(owner, t, key, REFERENCES[key], held ? ordered : null);
}

/** 19 February: the supplier's credit note for the price of B3 is recorded and applied, and the bill is payable less it. */
export async function creditThePrice(owner, t) {
  const { gross } = totalsOf(BILLS.B3);
  const credit = -totalsOf(BILLS.B3c).gross;
  const left = money(gross - credit, t.language);
  await owner.step('starts a credit note of the supplier for B3', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
    await app.tap(t('purchaseEntryAdd'));
    await app.tap(t('supplierCreditNoteTitle'));
    await app.choose(t('purchasesSupplier'), BILLS.B3.who);
    await app.tap(REFERENCES.B3);
    await app.see(t('supplierCreditNoteForBill', { reference: REFERENCES.B3 }));
  });
  await owner.step('types it as a part of one book, for want of a field for the price', async (app) => {
    await app.fill(t('supplierCreditNoteNumber'), REFERENCES.B3c);
    await app.fill(t('supplierCreditNoteQuantity'), PRICE_CREDIT);
    await app.see(t('supplierCreditNoteBillOwes', { amount: left }));
  });
  await owner.expectAmount(t('labelWithValue', { label: t('purchasesTotal'), value: '' }).trim(), credit);
  await owner.step('records and applies it', async (app) => {
    await app.tap(t('supplierCreditNoteSaveApply'));
    await app.see(t('supplierCreditNoteCorrects', { reference: REFERENCES.B3 })); // the page of the credit note opens
  });
  await startOver(owner, t);
  await owner.step('sees that B3 is no longer held and what is left to pay', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
    await app.tap(money(gross, t.language));
    await app.see(t('billStateLeft', { amount: left }));
  });
  await startOver(owner, t); // the bill lies open over the menu
}

/** What [rows] of the value of the stock say of the item [name] together: a row stands for each delivery of it. */
export function stockOf(rows, name, language) {
  return rows.map((row) => row.slice(name.length)).reduce((all, rest) => ({
    count: all.count + Number(/\d+/.exec(rest)?.[0] ?? 0), value: all.value + (centsIn(rest, language) ?? 0),
  }), { count: 0, value: 0 });
}

/** Compares the stock with [counts], how many of each item of GOODS lie there, each worth what it cost before VAT. */
export async function expectStock(owner, t, counts) {
  await startOver(owner, t); // what was sold or received on another page is not on this one yet
  await owner.step('opens the value of the stock', async (app) => {
    await open(app, [t('permModuleStock'), t('uxReportsTitle')], t('stockValueTitle'));
    await app.see(fixedWords(t('stockValueKnownTotal')));
  });
  const says = ({ count, value }) => count + ' for ' + amountText(value);
  let total = 0;
  for (const [key, count] of Object.entries(counts)) {
    const { name, cost } = GOODS[key];
    const expected = says({ count, value: count * cost });
    total += count * cost;
    await owner.step('counts "' + name + '" in the stock', async (app) => {
      const seen = says(stockOf(await app.rows(name), name, t.language));
      if (seen !== expected) throw Object.assign(new Error('expected ' + expected + ', seen ' + seen), { expected, seen });
    });
  }
  await owner.expectAmount(fixedWords(t('stockValueKnownTotal')), total);
}
