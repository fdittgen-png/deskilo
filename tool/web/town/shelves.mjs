// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the goods of a business lie, and what happens to them there: a place beside the main store, goods moved to it,
// goods thrown away, and the count at the end of the month. The places stand in "shelves" of the outfit in the plan, by the
// word that the scenario has for each: {"kiosk": "Kiosk"}. A place lies inside the main store, which the app makes itself:
// a sale takes from the main store and from every place in it.
import { open } from '../walk/ways.mjs';
import { ownerOf } from './standing.mjs';
import { heldAfter } from './stock.mjs';
import { Difference } from './stops.mjs';

/** The code of the main store, as the app makes it with the first goods. */
export const MAIN = 'MAIN';

/** The address of the place with [code]: every place of the plan lies inside the main store. */
const addressOf = (code) => MAIN + '-' + code;

/** The code that the robot gives the place called [name]: "Pickup shelf" is PICKUP. */
export const codeOfPlace = (name) => name.split(' ')[0].toUpperCase();

/** The places of a move, as [line] says them: {from, to} with their addresses; a word that the plan does not know is the main store. */
export function routeOf(plan, line) {
  const words = line.detail.split(' · ')[0].split(' → ');
  if (words.length !== 2) return null;
  const [from, to] = words.map((word) => {
    const known = Object.entries(plan.outfit?.shelves ?? {}).find(([key]) => key.toLowerCase() === word.toLowerCase());
    return known ? addressOf(codeOfPlace(known[1])) : MAIN;
  });
  return from === to ? null : { from, to };
}

/** Whether [line] moves goods between two places of the plan. */
export const movesGoods = (_, { line, plan }) => line.kind === 'Transfer' && !!routeOf(plan, line);

/** Whether [line] throws goods away, with the cause in its first word. */
export const discards = (_, { line }) => line.kind === 'Stock' && Number(line.qty) < 0 && / · discard$|^Discard · |^Breakage$/.test(line.detail);

/** Whether the business of [plan] keeps the thing that [line] counts. */
export const countsGoods = (_, { line, plan }) => !!plan.outfit?.items?.some(({ name }) => name === line.party);

/** Opens [page] of the stock, by the key of its title. */
export async function openStock(app, t, page) {
  await app.press('Escape');
  await open(app, [t('permModuleStock')], t(page));
  await app.idle();
}

/** Makes the places of the business of [plan], each inside the main store, through [person], who owns it. */
export async function makeShelves({ book, t }, person, plan) {
  for (const name of new Set(Object.values(plan.outfit?.shelves ?? {}))) {
    const code = codeOfPlace(name);
    await book.once('setup/' + plan.id + '/shelf/' + code, {
      look: () => person.step('looks whether the place "' + name + '" is there', async (app) => {
        await openPlaces(app, t);
        return (await app.words()).some((words) => words.includes(name)) ? { code } : null;
      }),
      act: () => person.step('makes the place "' + name + '"', async (app) => {
        await openPlaces(app, t);
        await app.tap(t('stockPlacesAdd'));
        await app.choose(t('stockPlaceKind'), t('stockPlaceKindZone'));
        await app.fill(t('stockPlaceCode'), code);
        await app.fill(t('stockPlaceName'), name);
        await app.choose(t('stockPlaceParent'), MAIN);
        await app.tap(t('stockEditSave'), { exact: true });
        await app.idle();
        await app.see(name);
        return { code };
      }),
    });
  }
}

/** Opens the page of the places, which stands under the setup of the stock. */
async function openPlaces(app, t) {
  await app.press('Escape');
  await open(app, [t('permModuleStock'), t('navLevelSetup')], t('stockPlacesTitle'));
  await app.idle();
}

/** What the list "On hand" of [words] says of [item] by the address of the place: a Map of quantities, all lots of a place together. */
export function heldAt(words, item) {
  const held = new Map();
  for (const one of words) {
    const plain = one.replace(/\s+/g, ' ');
    if (!plain.includes(item)) continue;
    const place = /\b(MAIN(?:-[A-Z]+)*)\b/.exec(plain)?.[1], quantity = /(?:^|\s)(-?\d+)(?:\s|$)/.exec(plain.replace(place ?? '', ''))?.[1];
    if (place && quantity !== undefined) held.set(place, (held.get(place) ?? 0) + Number(quantity));
  }
  return held;
}

/** Reads on the page what there is of [item], by place. The page has the name of its group in the menu, which stands above it. */
async function readHeld(app, t, item) {
  await openStock(app, t, 'stockItemsTitle'); // so that the group is unfolded
  await app.tap(t('permModuleStock'), { exact: true, nth: 1 });
  await app.idle();
  await app.see(t('stockTabOnHand'));
  if (await app.hasField(t('recordsFilter'))) await app.fill(t('recordsFilter'), item); // a long list holds only the rows in view
  await app.idle();
  return heldAt(await app.words({ each: true }), item); // two lots of one place are two rows that say the same
}

/** How many of [item] the page has at all places together. */
export const inAll = async (app, t, item) => [...(await readHeld(app, t, item)).values()].reduce((a, b) => a + b, 0);

/** Sends the form of the stock with its button [name], and reads what the app says when it lies on a day of a closed month. */
async function send(app, t, name) {
  await app.tap(t(name), { exact: true, nth: -1 });
  await app.idle();
  const refused = t('refusalBooksClosedPeriodDated');
  if ((await app.words()).some((words) => words.includes(refused))) throw new Error(refused);
}

/**
 * Whether the goods of [line] went although the step broke off: [now] is what the page has, [known] the book with what it
 * had before. True, or false when nothing went; anything else is for a person to look at.
 */
export function went(line, known, now, change) {
  const before = known?.before ?? (now === 0 && change > 0 ? 0 : undefined); // a place that has none got none
  if (before !== undefined && now - before === change) return true;
  if (before !== undefined && now === before) return false;
  throw new Error(line.id + ': it is not known whether these goods were moved; look at the movements by hand');
}

/** Moves the goods of [line] from one place to the other; the places of the plan are of one site, so they are there at once. */
export async function moveGoods(context, { line, plan }, asOwner = ownerOf) {
  const { book, t } = context, { from, to } = routeOf(plan, line), quantity = Number(line.qty);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: (known) => owner.step('looks whether "' + line.party + '" was moved', async (app) => {
      const now = (await readHeld(app, t, line.party)).get(to) ?? 0;
      return went(line, known, now, quantity) ? { from, to, quantity } : null;
    }),
    act: () => owner.step('moves ' + quantity + ' "' + line.party + '" from ' + from + ' to ' + to, async (app) => {
      const before = await readHeld(app, t, line.party);
      if ((before.get(from) ?? 0) < quantity) throw new Error(from + ' holds ' + (before.get(from) ?? 0) + ' "' + line.party + '" and not ' + quantity);
      book.write(line.id, { state: 'started', before: before.get(to) ?? 0 });
      await openStock(app, t, 'stockTransfersTitle');
      await app.tap(t('stockMoveOpen'));
      await app.choose(t('expenseSupplyItem'), line.party);
      await app.choose(t('stockMoveFrom'), from);
      await app.choose(t('stockTransferReceiveTo'), to);
      await app.fill(t('purchasesQuantity'), String(quantity));
      await send(app, t, 'stockMoveSubmit');
      const after = await readHeld(app, t, line.party);
      if ((after.get(to) ?? 0) - (before.get(to) ?? 0) !== quantity) throw new Error(to + ' does not hold ' + quantity + ' more "' + line.party + '"');
      return { from, to, quantity };
    }),
  });
}

/** What the app calls the cause of a loss that the scenario begins its words with. */
const CAUSES = { Damaged: 'stockLossCauseDamaged', Breakage: 'stockLossCauseDamaged', Discard: 'stockLossCauseDamaged', Expired: 'stockLossCauseExpired', Missing: 'stockLossCauseMissing', Spoiled: 'stockLossCauseSpoiled' };

/** Takes what [line] throws away out of the stock, as a loss with its cause and the words of the scenario as the note. */
export async function discard(context, { line, plan }, asOwner = ownerOf) {
  const { book, t } = context, quantity = Math.abs(Number(line.qty));
  const cause = CAUSES[line.detail.split(' ')[0]] ?? 'stockLossCauseOther'; // the note keeps the words in any case
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: (known) => owner.step('looks whether "' + line.party + '" was thrown away', async (app) => (went(line, known, await inAll(app, t, line.party), -quantity) ? { quantity } : null)),
    act: () => owner.step('throws away ' + quantity + ' "' + line.party + '"', async (app) => {
      const before = await inAll(app, t, line.party);
      book.write(line.id, { state: 'started', before });
      await openStock(app, t, 'stockTransfersTitle');
      if (!await app.has(t('stockTakeOutOpen'))) await app.tap('More', { exact: true }); // a narrow bar keeps it there
      await app.tap(t('stockTakeOutOpen'));
      await app.tap(t('stockTakeOutLoss'));
      await app.choose(t('expenseSupplyItem'), line.party);
      await app.choose(t('stockMoveFrom'), MAIN);
      await app.fill(t('purchasesQuantity'), String(quantity));
      await app.choose(t('stockLossCauseLabel'), t(cause));
      await app.fill(t('stockLossNoteLabel'), line.detail);
      await send(app, t, 'stockTakeOutSubmit');
      const after = await inAll(app, t, line.party);
      if (before - after !== quantity) throw new Error('the stock went from ' + before + ' to ' + after + ' "' + line.party + '"');
      return { quantity };
    }),
  });
}

/** Counts [quantity] of [item] at [place], the code of the place alone, and has the count applied; one that [differs] is waited for, as the list shows it a moment later. */
export async function countOne(app, t, { item, place, quantity, differs }) {
  await openStock(app, t, 'stockCountsTitle');
  await app.tap(t('stockCountsOpen'), { exact: true });
  await app.choose(t('stockCountsItem'), item);
  await app.choose(t('stockCountsPlace'), place); // this list has the code alone, before the name
  await app.fill(t('stockCycleLineCounted'), String(quantity));
  await send(app, t, 'stockCountsSubmit');
  if (differs) await app.see(t('stockCountsApply'));
  if (await app.has(t('stockCountsApply'))) await app.tap(t('stockCountsApply'), { exact: true, nth: 0 });
  await app.idle();
}

/**
 * Counts the thing of [line] at each place that holds it and has the counts applied. The scenario says how many there are
 * in all; where they lie, only the page knows, and each count has to find no difference there.
 */
export async function countGoods(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, due = Number(line.qty);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // a count says what lies there: said twice, it is still so
    act: () => owner.step('counts ' + due + ' "' + line.party + '"', async (app) => {
      const held = await readHeld(app, t, line.party), sum = [...held.values()].reduce((a, b) => a + b, 0);
      if (sum !== due) throw new Difference(line.id + ': the page holds ' + sum + ' "' + line.party + '", the scenario ' + due + ', the lines done ' + heldAfter(file, plan.id, line.party, line.date, book));
      for (const [place, quantity] of held.size ? held : [[MAIN, 0]]) {
        await countOne(app, t, { item: line.party, place: place.split('-').at(-1), quantity });
      }
      return { compared: { held: due } };
    }),
  });
}
/** The count of the last day comes after everything else that moves goods on it. */
countGoods.last = true;
