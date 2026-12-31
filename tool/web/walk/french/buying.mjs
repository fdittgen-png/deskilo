// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: what the business buys, the rent and the goods, and what then lies in its stock. The amounts come from
// french_month.mjs, never from the app.
import { BILLS, totalsOf } from '../french_month.mjs';
import { fixedWords } from '../guard.mjs';
import { addItem, addSupplier, approveBill, findFeature, money, open, orderItem, startOrder, startOver } from '../ways.mjs';
import { typedAmount } from './sales.mjs';

/** What is bought and sold: the price with its VAT in it, the VAT rate where it is not the usual one, the cost in cents. */
export const GOODS = {
  book: { name: 'Livre Les quais de Lyon', list: '21,10', rate: 'Réduit 5,5 %', cost: 1200 },
  mug: { name: 'Tasse des Deux Rives', list: '12,00', cost: 400 },
};

/** The number on the paper of each bill; the bank names it when the bill is paid. */
export const REFERENCES = { B0: 'LOYER-2027-02', B1: 'QUAI-1041', B2: 'QUAI-1057' };

/** The lines of the bill [key] as they are ordered: "10 books at 12.00" is ten of the item book. */
export const orderOf = (key) => BILLS[key].lines.map(([what]) => {
  const [, quantity, kind] = /^(\d+) (book|mug)s? at/.exec(what);
  return { item: GOODS[kind], quantity };
});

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

/** Opens the bill [key] by the words [shown], compares its total with the paper, sends it for approval and approves it. */
async function approve(owner, t, key, shown) {
  await owner.step('opens the bill ' + key, async (app) => {
    await app.tap(shown);
    await app.see(t('purchasesSubmitAction'));
  });
  await owner.expectAmount(t('labelWithValue', { label: t('purchasesTotal'), value: '' }).trim(), totalsOf(BILLS[key]).gross);
  await approveBill(owner, t);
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

/** Orders what the bill [key] charges, receives it, records the bill from the order and approves it. */
export async function buyGoods(owner, t, key) {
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
    await app.see(money(totalsOf(BILLS[key]).gross, t.language));
  });
  await owner.step('receives the goods of ' + key, async (app) => {
    await app.tap(t('purchaseOrderReceive'));
    await app.tap(t('purchaseOrderReceiveSubmit'));
    await app.see(t('bankOutRecordBill'));
  });
  await owner.step('records the bill ' + key + ' from its order', async (app) => {
    await app.tap(t('bankOutRecordBill'));
    await app.fill(t('purchasesReference'), REFERENCES[key]);
    await app.tap(t('purchasesSave'));
    await app.see(t('purchaseOrderStateReceived')); // the open form hides the order under it
  });
  await approve(owner, t, key, REFERENCES[key]);
}

/** Compares the stock with [counts], how many of each item of GOODS lie there, each worth what it cost before VAT. */
export async function expectStock(owner, t, counts) {
  await owner.step('opens the value of the stock', async (app) => {
    await open(app, [t('permModuleStock')], t('stockValueTitle'));
    await app.see(fixedWords(t('stockValueKnownTotal')));
  });
  let value = 0;
  for (const [key, count] of Object.entries(counts)) {
    const { name, cost } = GOODS[key];
    value += count * cost;
    await owner.expectAmount(name, count * cost);
    await owner.step('counts "' + name + '" in the stock', async (app) => {
      const said = (await app.words()).join(' ');
      const seen = /\d+/.exec(said.slice(said.indexOf(name) + name.length))?.[0];
      if (seen !== String(count)) throw Object.assign(new Error('expected ' + count + ', seen ' + seen), { expected: String(count), seen });
    });
  }
  await owner.expectAmount(fixedWords(t('stockValueKnownTotal')), value);
}
