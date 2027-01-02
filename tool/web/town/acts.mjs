// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How each kind of line of the scenario is done in the app, by the person it belongs to. An act gets the line and the
// plan of its business, and keeps what the app gave under the ID of the line in the book.
import { doubtful, throughStatements } from './before.mjs';
import { codeOf, join, joinRecords, letIn, personCalled } from './people.mjs';
import { ownerOf } from './standing.mjs';
import { joinsWithShare, setShare } from './fees.mjs';
import { recordHours, recordsHours } from './hours.mjs';
import { billMonth, billsMonth, chargePass } from './months.mjs';
import { billsPass, compareLeft, manageMember, sellPass, usesPass } from './passes.mjs';
import { bringCards, matchCards, paysCards } from './cards.mjs';
import { billsOrder, deliver, delivers, takenByOrder } from './deliveries.mjs';
import { invoiceOrder, invoicesOrder } from './orderbills.mjs';
import { credit, creditedBeforePaid, creditedBySupplier, creditsCustomer, payBack, payCredited, paysBack, takeSupplierCredit } from './returns.mjs';
import { checkStock, takenBySales } from './stock.mjs';
import { booksDesk, booksRoom, comeIn, reserveDesk, reserveRoom } from './bookings.mjs';
import { bookPlace, comeToClass, isOfClass, readRoster, sellProduct, sellsProduct } from './classes.mjs';
import { CLOSING } from './closing.mjs';
import { makeFile, makesFile } from './exports.mjs';
import { askLeave, asksLeave } from './leave.mjs';
import { billProject, billsProject, makeOrder, ordersFromQuotes, quotes, sendQuote } from './quotes.mjs';
import { bookForClient, booksLesson, comeToLesson, freePlace, holdsLesson, letWait, replacesTeacher, replaceTeacher, sellsTicket, useCard, usesCard } from './lessons.mjs';
import { comparePlan, readsPlan } from './plans.mjs';
import { putOnTab, putsOnTab, takenByTab } from './tabs.mjs';
import { closeDay, closesTill, sell, sellsAtTill, sellsWeek, sellWeek } from './till.mjs';
import { countsWeek, readsDay } from './weektill.mjs';
import { billBottles, billsBottles, bringsBottles, orderBottles, ordersBottles, receiveBottles } from './cellar.mjs';
import { acceptPhase, assign, beginPhase, compareSheet, compareSum, finish, givesToOne, ofProject, phaseOf, planHours, reviewBilling, reviewsBilling, sheetsHours, sumsHours } from './projects.mjs';
import { bringBack, comesBack, looksAt, readCondition } from './goodsback.mjs';
import { chases, remind, stopsReminding } from './reminders.mjs';
import { bringRefund, comesFromSupplier, matchesNote, matchNote } from './moneyback.mjs';
import { countGoods, countsGoods, discard, discards, moveGoods, movesGoods } from './shelves.mjs';
import { approvesHours, compareWageHours, isUnbilled, setAside } from './wages.mjs';
import { bill, documentOf, euros, fromStock, goodsOf, invoice, match, matches, matchSupplier, ofNoSupplier, onStatement, order, paysSupplier, receive, settle } from './trade.mjs';

/** Whether [line] is the bill of a supplier, of a business of the town or of one outside. */
const buys = ({ file }, { line, plan }) => documentOf(file, line)?.Buyer === plan.id && Number(documentOf(file, line).EUR) > 0 && !ofNoSupplier(file, { line, plan });

/** Whether [doc], one of the later part of the scenario, is a plain sale of [plan]: no deposit, no gift card, nothing of a till or a platform, no credit. */
const sellsMore = (doc, plan) => doc.Seller === plan.id && doc.CCY === 'EUR' && Number(doc.EUR) > 0 && !plan.outfit?.leaveOut?.includes(doc.Buyer)
  && !/[Dd]eposit|[Gg]ift|^Pass|class card|Insurance|held for client|^Platform|^Marketplace|not (income|turnover)/.test(doc.Description);

/** Whether [line] sells what an invoice with a line of text can say: a pass and a class have a sale of their own. */
const invoices = ({ file }, { line, plan }) => {
  const doc = documentOf(file, line);
  if (doc?.ID.startsWith('X')) return sellsMore(doc, plan);
  return doc?.Seller === plan.id && doc.CCY === 'EUR' && /association dues|^Lease|^Workshop room|^Salon · \d+ classes|^Sketch workshop|^Annexe hire|^Substitute teaching|outside invoice|^Lamp$/.test(doc.Description);
};

/** What [context] can do for the line of [the], or null: a kind may have a way for some of its lines only. */
export function wayOf(context, the, acts = ACTS) {
  if (!Object.hasOwn(acts, the.line.kind)) return null;
  const way = acts[the.line.kind];
  return typeof way === 'function' ? way : way.find(({ can }) => can(context, the))?.act ?? null;
}

/**
 * Whether the book of [context] has [line] of the business of [plan] with all its parts: an act of several parts names
 * those after its first, and a run that was stopped between two of them goes on with the next.
 */
export const isDone = ({ book, file }, { line, plan }, acts = ACTS) => book.of(line.id)?.state === 'done'
  && (acts[line.kind]?.parts?.({ line, plan }, { file }) ?? []).every((part) => book.of(line.id + part)?.state === 'done');

/** Whether [plan] has a customer from its file with the name that [line] says; who joins gets that record too. */
const isCustomer = ({ line, plan }) => !!plan.outfit?.customers?.some((c) => c.name === line.party);

/** Each kind that has a way, with what is done for one of its lines: one act, or the first of several that can do it. */
export const ACTS = {
  Delivery: [{ can: delivers, act: deliver }],
  Pickup: [{ can: delivers, act: deliver }],
  'Credit note': [{ can: creditsCustomer, act: credit }, { can: creditedBySupplier, act: takeSupplierCredit }],
  Refund: [{ can: paysBack, act: payBack }, { can: comesFromSupplier, act: bringRefund }],
  'Cash count': [{ can: countsWeek, act: closeDay }, { can: readsDay, act: closeDay }],
  PO: [{ can: ordersBottles, act: orderBottles }, { can: ({ file }, { line }) => !!goodsOf(file, line), act: order }],
  Stock: [{ can: bringsBottles, act: receiveBottles }, { can: ({ file }, { line }) => line.detail === 'Receipt' && !!goodsOf(file, line), act: receive }, { can: takenBySales, act: checkStock }, { can: takenByTab, act: checkStock }, { can: takenByOrder, act: checkStock }, { can: discards, act: discard }, { can: comesBack, act: bringBack }],
  Inspection: [{ can: looksAt, act: readCondition }],
  Transfer: [{ can: movesGoods, act: moveGoods }],
  Count: [{ can: countsGoods, act: countGoods }],
  Order: [{ can: ({ file }, { line }) => !!goodsOf(file, line), act: order }],
  Document: [{ can: billsBottles, act: billBottles }, { can: sellsWeek, act: sellWeek }, { can: buys, act: bill }, { can: invoicesOrder, act: invoiceOrder }, { can: invoices, act: invoice }, { can: ({ file }, the) => !!fromStock(file, the), act: invoice }, { can: billsOrder, act: invoice }, { can: sellsTicket, act: invoice }, { can: billsProject, act: billProject }, { can: sellsProduct, act: sellProduct }, { can: billsPass, act: chargePass }, { can: billsMonth, act: billMonth }, { can: closesTill, act: closeDay }],
  'Time entry': [{ can: recordsHours, act: recordHours }],
  'Billing review': [{ can: reviewsBilling, act: reviewBilling }],
  Baseline: [{ can: ofProject, act: planHours }],
  Kickoff: [{ can: ofProject, act: beginPhase }],
  Assign: [{ can: givesToOne, act: assign }],
  Deliverable: [{ can: ofProject, act: finish }],
  Milestone: [{ can: ({ file }, the) => ofProject(null, the) && !!phaseOf(file, the), act: acceptPhase }],
  'Time summary': [{ can: sumsHours, act: compareSum }],
  'Private time summary': [{ can: sumsHours, act: compareSum }],
  Timesheet: [{ can: sheetsHours, act: compareSheet }],
  Payroll: [{ can: approvesHours, act: compareWageHours }],
  Receipt: [{ can: sellsAtTill, act: sell }],
  Reservation: [{ can: booksDesk, act: reserveDesk }, { can: isOfClass, act: bookPlace }],
  Yoga: [{ can: isOfClass, act: readRoster }],
  Attendance: [{ can: isOfClass, act: comeToClass }, { can: holdsLesson, act: comeToLesson }],
  French: [{ can: holdsLesson, act: readRoster }],
  Workshop: [{ can: holdsLesson, act: readRoster }],
  Online: [{ can: booksLesson, act: bookForClient }],
  Phone: [{ can: booksLesson, act: bookForClient }],
  Assignment: [{ can: replacesTeacher, act: replaceTeacher }],
  Waitlist: [{ can: booksLesson, act: letWait }],
  Cancel: [{ can: booksLesson, act: freePlace }],
  Promote: [{ can: booksLesson, act: bookForClient }],
  Quote: [{ can: quotes, act: sendQuote }],
  'Sales order': [{ can: ordersFromQuotes, act: makeOrder }],
  'Check-in': [{ can: booksDesk, act: comeIn }],
  Room: [{ can: booksRoom, act: reserveRoom }],
  Entitlement: [{ can: readsPlan, act: comparePlan }],
  Tab: [{ can: putsOnTab, act: putOnTab }],
  'Supplier bill': [{ can: buys, act: bill }],
  Settlement: [{ can: paysCards, act: bringCards }, { can: onStatement, act: settle }],
  'Bank match': [{ can: paysCards, act: matchCards }, { can: matches, act: match }, { can: isUnbilled, act: setAside }, { can: creditedBeforePaid, act: (context, the) => payCredited(context, the, matchSupplier) }, { can: paysSupplier, act: matchSupplier }, { can: matchesNote, act: matchNote }],
  Reminder: [{ can: chases, act: remind }],
  'Follow-up': [{ can: chases, act: remind }],
  Escalation: [{ can: chases, act: remind }],
  'Stop reminders': [{ can: chases, act: stopsReminding }],
  Export: [{ can: makesFile, act: makeFile }],
  Leave: [{ can: asksLeave, act: (context, the) => askLeave(context, the) }],
  ...CLOSING,

  /** The balance at the beginning came with the setup, as the first statement of the bank: the page has to show its amount. */
  Opening: async (context, { line, plan }) => {
    const { book, t } = context, amount = euros(Math.round(Number(line.qty) * 100));
    if (book.of('setup/' + line.business + '/opening')?.state !== 'done') throw new Error('the setup has not brought the opening balance');
    const owner = await ownerOf(context, plan);
    await book.once(line.id, {
      look: async () => null, // it only reads
      act: () => owner.step('reads the opening balance on the page of the bank', async (app) => {
        if (!await throughStatements(app, t, (words) => words.some((one) => one.includes('Opening balance') && one.includes(amount)))) doubtful(line, 'no movement "Opening balance" has ' + amount);
        return { by: 'setup', compared: { cents: Math.round(Number(line.qty) * 100) } };
      }),
    });
  },

  /** Somebody joins with the code, the owner lets them in, their customer record becomes one with the new member, and they get their share. */
  Join: async (context, { line, plan }) => {
    const who = personCalled(context.file, plan.id, line.party);
    const code = await codeOf(context, await ownerOf(context, plan), plan);
    await join(context, who, plan.name, code, line.id);
    await letIn(context, await ownerOf(context, plan), plan, 1, line.id + '/in');
    if (isCustomer({ line, plan })) {
      await joinRecords(context, await ownerOf(context, plan), who, line.id + '/one');
    }
    await setShare(context, await ownerOf(context, plan), plan, who, line.id + '/share', manageMember);
  },

  /** The owner sells the member the pass with as many half-days as the line says; its document may have sold it already. Half-days used are compared. */
  Pass: [{ can: (_, { line }) => Number(line.qty) > 0, act: sellPass }, { can: usesCard, act: useCard }, { can: usesPass, act: compareLeft }],
};
/** It only reads, whatever date the business stands on: nobody goes back to the first day for it. */
ACTS.Opening.anyDay = true;
/** The owner lets them in, joins their two records and gives them their share. */
ACTS.Join.parts = (the, context) => ['/in', ...(isCustomer(the) ? ['/one'] : []), ...(joinsWithShare(context, the) ? ['/share'] : [])];
