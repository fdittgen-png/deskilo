// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A clothes shop adds three goods to its list, and what each asks its owner to type, to choose and to press is counted
// (Person.task): a simple item, one bought in boxes and sold in packs, and a shirt in 40 variants. The form grew for the
// last two, and the first may not cost more for it. What comes before a task is set-up and counts for nothing: the
// business, the box and the pack among its units, and its dimensions with their values.
import { createBusiness, newItem, open, openSetting, registerForVat, signIn, startOver } from '../ways.mjs';

/** What the goods come in; the code of a unit is what the app keeps it under. */
const PACKAGES = [{ code: 'box', name: 'Box' }, { code: 'pack', name: 'Pack' }];

/** What a shirt differs in: 4 colours, 5 sizes and 2 cloths are 40 variants. */
const DIMENSIONS = [
  { name: 'Colour', values: ['White', 'Black', 'Navy', 'Red'] },
  { name: 'Size', values: ['S', 'M', 'L', 'XL', 'XXL'] },
  { name: 'Cloth', values: ['Cotton', 'Linen'] },
];
const VARIANTS = DIMENSIONS.reduce((all, { values }) => all * values.length, 1);

/** Makes the box and the pack: an item can only be bought or sold in a unit of the business. A new shop has units switched on. */
async function addPackages(owner, t) {
  for (const { code, name } of PACKAGES) {
    await owner.step('adds the unit "' + name + '"', async (app) => {
      await openSetting(app, t, t('deploymentKindMasterData'));
      await app.tap(t('featureUnitsOfMeasureTitle'));
      await app.idle();
      await app.tap(t('measureUnitNew'));
      await app.fill(t('measureUnitCodeField'), code);
      await app.fill(t('measureUnitNameField'), name);
      await app.choose(t('measureUnitDimensionField'), t('measureDimensionPackage'));
      await app.fill(t('measureUnitFactorField'), '1');
      await app.tap(t('commonSave'));
      await app.see(name);
    });
  }
}

/** Makes the dimensions, which only the form of an item leads to. Nothing of that item is typed, so none is left behind. */
async function addDimensions(owner, t) {
  await owner.step('opens the dimensions from a new item', async (app) => {
    await open(app, [t('permModuleStock')], t('stockItemsTitle'));
    await app.tap(t('stockItemAddButton'));
    await app.set(t('stockItemUseVariants'), true);
    await app.tap(t('stockDimensionsManage'));
    await app.see(t('stockDimensionAdd'));
  });
  for (const { name, values } of DIMENSIONS) {
    await owner.step('adds the dimension "' + name + '"', async (app) => {
      await app.tap(t('stockDimensionAdd'));
      await app.see(t('stockDimensionAddValue')); // the form under it has a field of the same name
      await app.fill(t('stockDimensionName'), name);
      for (const value of values) {
        await app.tap(t('stockDimensionAddValue'));
        await app.fill(t('stockDimensionValue'), value, { nth: -1 });
      }
      await app.tap(t('stockEditSave'));
      await app.see(t('stockDimensionAdd')); // the open form hides the list under it
      await app.see(name);
    });
  }
  await startOver(owner, t);
}

/** Goes to the list of the items, on which each of the tasks begins. */
const toItems = (owner, t) => owner.step('goes to the items', (app) => open(app, [t('permModuleStock')], t('stockItemsTitle')));

/** Opens the form and types what every item asks for: its [name] and its price. */
const startItem = (owner, t, item) => owner.step('types "' + item.name + '" and its price', (app) => newItem(app, t, item));

/** Saves the open item [name] and finds it in the list. */
const saveItem = (owner, t, { name }) => owner.step('saves "' + name + '"', async (app) => {
  await app.tap(t('stockEditSave'));
  await app.see(t('stockItemAddButton')); // the open form hides the list under it
  await app.see(name);
});

/** A name and a price: whoever sells one thing never has to look at what the form can do besides. */
async function addSimple(owner, t) {
  const cap = { name: 'Wool cap', list: '18.00' };
  await toItems(owner, t);
  await owner.task('I sell caps.', async () => {
    await startItem(owner, t, cap);
    await saveItem(owner, t, cap);
  });
}

/** A box holds 12 pairs and a pack 3. The price of the pack follows from that of the pair. */
async function addPacked(owner, t) {
  const socks = { name: 'Sports socks', list: '6.00' };
  await toItems(owner, t);
  await owner.task('I buy socks in boxes and sell them in packs.', async () => {
    await startItem(owner, t, socks);
    await owner.step('says what a box and a pack hold', async (app) => {
      await app.set(t('stockItemUsePacks'), true); // the first unit is asked for at once
      await app.choose(t('stockEditUnitName'), 'Box');
      await app.fill(t('stockEditFactorNum'), '12');
      await app.tap(t('stockEditAddUnit'));
      await app.choose(t('stockEditUnitName'), 'Pack', { nth: -1 });
      await app.fill(t('stockEditFactorNum'), '3', { nth: -1 });
    });
    await owner.step('buys it in boxes', (app) => app.choose(t('stockEditPurchaseUnit'), 'Box'));
    await owner.step('sells it in packs', async (app) => {
      await app.tap(t('featureMore'), { exact: true });
      await app.choose(t('stockEditSaleUnit'), 'Pack');
    });
    await saveItem(owner, t, socks);
  });
}

/** The same shirt in every colour, size and cloth, each with a bar code of its own. */
async function addShirt(owner, t) {
  const shirt = { name: 'Summer shirt', list: '35.00' };
  const ticked = t('stockVariantsTicked', { ticked: String(VARIANTS), all: String(VARIANTS) });
  await toItems(owner, t);
  await owner.task('I sell one shirt in 40 variants.', async () => {
    await startItem(owner, t, shirt);
    await owner.step('chooses the colours, sizes and cloths', async (app) => {
      await app.set(t('stockItemUseVariants'), true);
      for (const value of DIMENSIONS.flatMap(({ values }) => values)) await app.tap(value, { exact: true });
      await app.see(ticked);
    });
    await owner.step('numbers the bar codes from the first one', async (app) => {
      await app.fill(t('stockItemNewBarcode'), 'SHIRT-001', { below: ticked });
      await app.tap(t('stockVariantsFillCodes'));
      await app.see(t('stockVariantsFilled', { count: VARIANTS - 1 }));
    });
    await saveItem(owner, t, shirt);
  });
}

export default {
  name: 'goods',
  people: ['owner'],
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, 'Atelier Vauban', { country: 'countryNameFR', kind: 'businessKindDescShop' });
    await registerForVat(owner, t); // the price of an item is typed with the VAT in it
    await addPackages(owner, t);
    await addDimensions(owner, t);
    await addSimple(owner, t);
    await addPacked(owner, t);
    await addShirt(owner, t);
  },
};
