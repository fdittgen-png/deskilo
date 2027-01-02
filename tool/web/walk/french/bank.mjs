// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: the bank. Its statements, up to 10, 19 and 28 February, come as files of the bank (ISO 20022, camt.053),
// which state each movement on its own day and the balance before and after; then every movement is given its end.
import { BANK, BILLS, LEFT, ONLINE, SALES, totalsOf } from '../french_month.mjs';
import { fixedWords } from '../guard.mjs';
import { money, open, reference, shownDay, startOver } from '../ways.mjs';
import { REFERENCES } from './buying.mjs';
import { numberOf } from './sales.mjs';
import { february } from './setup.mjs';

/** The name of the bank account in the app, by which the file names it too. */
export const ACCOUNT = 'Compte courant';

const PAYOUT = 'payout 1 of the provider: F3 less its fee';
const PAYOUT_2 = 'payout 2 of the provider: F7 and F8 less the fees';
const BACK = 'A1 paid back';
const RENT = 'B0, the rent';
const PART = 'F4, a part';
const OWN_MONEY = 'own money put in';
const REST = 'F4, another part; the last 5.00 are given up';
const CARD_BACK = 'the provider takes the refund of F8';
const BACK_1 = 'A3 paid back, part 1';
const BACK_2 = 'A3 paid back, part 2';
const UNKNOWN = 'M. Lambert, whom nobody knows';
const B3_PAID = 'B3 less its credit';
const F6_PART = 'F6, a part';
const CHARGES = 'charges of the bank';
const PROVIDER = 'Paiement en ligne Rhône';

/** What a customer writes who names the invoice [key]: its number and the reference made of it. */
const naming = (key) => numberOf(key) + ' ' + reference(numberOf(key));

/** Who stands on the statement for each movement of french_month.mjs, and the words of the bank. The provider is made up. */
export const SAYS = {
  [OWN_MONEY]: ['Camille Rivet', 'Apport personnel'],
  F1: [SALES.F1.who, naming('F1')],
  F2: [SALES.F2.who, naming('F2')],
  [PAYOUT]: [PROVIDER, 'Versement ' + numberOf('F3')],
  [RENT]: [BILLS.B0.who, REFERENCES.B0],
  B1: [BILLS.B1.who, REFERENCES.B1],
  [PART]: [SALES.F4.who, 'Acompte ' + numberOf('F4')],
  F5: [SALES.F5.who, naming('F5')],
  [PAYOUT_2]: [PROVIDER, 'Versement du 11 au 13 février'],
  [BACK]: [SALES.A1.who, 'Remboursement ' + numberOf('A1')],
  B2: [BILLS.B2.who, REFERENCES.B2],
  F9: [SALES.F9.who, naming('F9')],
  [REST]: [SALES.F4.who, 'Solde ' + numberOf('F4')],
  [CARD_BACK]: [PROVIDER, 'Remboursement ' + numberOf('A2')],
  [BACK_1]: [SALES.A3.who, 'Remboursement ' + numberOf('A3')],
  [UNKNOWN]: ['M. Lambert', 'Merci'],
  [B3_PAID]: [BILLS.B3.who, REFERENCES.B3],
  [F6_PART]: [SALES.F6.who, 'Acompte ' + numberOf('F6')],
  [BACK_2]: [SALES.A3.who, 'Remboursement ' + numberOf('A3')],
  [CHARGES]: ['Banque du Rhône', 'Frais de tenue de compte, février'],
};

const sum = (list) => list.reduce((all, one) => all + one, 0);

/** The movements of french_month.mjs between two days of February, both of them included. */
export const paidBetween = (first, last) => BANK.filter(({ day }) => day >= first && day <= last);

/** The movements of french_month.mjs from 1 to 10 February. */
export const paidByTenth = () => paidBetween(1, 10);

/** What lay on the account before the first of [lines], which begin with a new day. */
export const openingOf = (lines) => sum(BANK.filter(({ day }) => day < lines[0].day).map(({ amount }) => amount));

/** What customers had paid by [day]: whole, with what the provider kept of it. The app does not take off what was paid back. */
export const receivedBy = (day) => sum(paidBetween(1, day).map(({ text, amount }) => {
  const online = { [PAYOUT]: ['F3'], [PAYOUT_2]: ['F7', 'F8'] }[text];
  return online ? sum(online.map((key) => ONLINE[key])) : text.startsWith('F') ? amount : 0;
}));

const xml = (text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;');
const amountOf = (cents) => '<Amt Ccy="EUR">' + (Math.abs(cents) / 100).toFixed(2) + '</Amt><CdtDbtInd>' + (cents < 0 ? 'DBIT' : 'CRDT') + '</CdtDbtInd>';
const dayOf = (day) => '<Dt>' + february(day) + '</Dt>';
const balance = (code, cents, day) =>
  '<Bal><Tp><CdOrPrtry><Cd>' + code + '</Cd></CdOrPrtry></Tp>' + amountOf(cents) + '<Dt>' + dayOf(day) + '</Dt></Bal>';

/** The [nth] file of the bank, with [lines] for the account named [account], on which [opening] lay before the first of them. */
export function statementOf(lines, { account, opening = 0, nth = 1 }) {
  const entries = lines.map(({ day, text, amount }, i) => {
    const [who, words] = SAYS[text];
    const party = amount < 0 ? 'Cdtr' : 'Dbtr';
    return '<Ntry>' + amountOf(amount) + '<Sts><Cd>BOOK</Cd></Sts><BookgDt>' + dayOf(day) + '</BookgDt><ValDt>' + dayOf(day)
      + '</ValDt><AcctSvcrRef>FEV-' + day + '-' + i + '</AcctSvcrRef><NtryDtls><TxDtls><RltdPties><' + party + '><Nm>' + xml(who)
      + '</Nm></' + party + '></RltdPties><RmtInf><Ustrd>' + xml(words) + '</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>';
  });
  const closing = opening + sum(lines.map(({ amount }) => amount));
  return '<?xml version="1.0" encoding="UTF-8"?>\n<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08"><BkToCstmrStmt>'
    + '<GrpHdr><MsgId>FEV-' + nth + '</MsgId><CreDtTm>' + february(lines.at(-1).day) + 'T18:00:00</CreDtTm></GrpHdr><Stmt><Id>2027-02-' + nth + '</Id>'
    + '<Acct><Id><Othr><Id>' + xml(account) + '</Id></Othr></Id><Ccy>EUR</Ccy></Acct>' + balance('OPBD', opening, lines[0].day)
    + balance('CLBD', closing, lines.at(-1).day) + entries.join('') + '</Stmt></BkToCstmrStmt></Document>\n';
}

/** Reads the [nth] file of the bank in and compares the balance the app comes to with the paper. */
async function readFile(owner, t, lines, nth) {
  const opening = openingOf(lines);
  const plain = (text) => text.replace(/\s+/g, ' ');
  await owner.step('hands the file of the bank over', async (app) => {
    await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
    await app.upload(t('bankImportAction'), 'releve-fevrier-' + nth + '.xml', statementOf(lines, { account: ACCOUNT, opening, nth }));
    await app.see(t('bankPreviewClosing'));
    const unknown = plain(t('bankPreviewAccountUnknown', { account: ACCOUNT }));
    if ((await app.words()).some((line) => plain(line).includes(unknown))) await app.choose(t('bankPreviewAccount'), ACCOUNT);
  });
  const closing = opening + sum(lines.map(({ amount }) => amount));
  await owner.expectAmount(t('bankPreviewClosing'), closing);
  await owner.step('reads its ' + lines.length + ' movements in', async (app) => {
    await app.tap(t('bankPreviewImport', { count: lines.length }));
    await app.see(t('bankImported', { created: lines.length }).split(',')[0]);
    await app.see(t('bankCheckAddsUp'));
  });
  await owner.expectAmount(t('bankCheckSum').split('{movements}')[1].split('{closing}')[0].trim(), closing); // "= fin"
}

/** The first day of each statement of the month. */
const STATEMENTS = [1, 12, 20];

/**
 * How the row of the movement of [cents] begins: with the amount and the day. The day tells money that came from the same
 * amount that left, whose row holds the same words behind its minus.
 */
export function movementRow(cents, language) {
  const { day } = BANK.find(({ amount }) => amount === cents);
  return money(cents, language) + ' · ' + shownDay(february(day), language);
}

/**
 * Opens the movement of [cents]. After a step that failed the page is loaded again and shows no statement: the one that
 * holds the movement is opened first then, so that one failure does not take the next steps with it.
 */
async function openMovement(app, t, cents) {
  await app.see(t('bankPageStatements')); // the page loaded again is drawn before it is read
  await app.idle();
  // the page says in plain words that a statement is to be chosen; no control is named so
  if (await app.see(t('bankPageChoose'), { timeout: 0 }).then(() => true, () => false)) {
    const { day } = BANK.find(({ amount }) => amount === cents);
    await app.tap(shownDay(february(STATEMENTS.findLast((first) => first <= day)), t.language) + ' –');
  }
  await app.tap(movementRow(cents, t.language));
}

/** Pays the bill [key] with the movement of [gross], its total unless a credit was taken off, and reads that nothing of it stays open. */
async function payBill(owner, t, key, { gross } = totalsOf(BILLS[key])) {
  const confirm = t('bankOutConfirmBill', { amount: money(gross, t.language), number: REFERENCES[key] });
  await owner.step('finds the bill ' + key + ' for its movement', async (app) => {
    await openMovement(app, t, -gross);
    await app.see(t('bankSplitReviewTitle'));
    await app.idle();
    if (!await app.has(confirm)) await app.tap(BILLS[key].who + ' · ' + money(gross, t.language)); // not chosen by itself
  });
  await owner.expectAmount(t('bankOutEquation').split('{left}')[1].trim(), 0, { before: true }); // "0,00 € encore dû"
  await owner.step('confirms that ' + key + ' is paid', async (app) => {
    await app.tap(confirm);
    await app.see(t('bankReviewSettles', { numbers: REFERENCES[key] }));
  });
}

/** Takes the movement of [cents] as a part of the invoice [key], which it names and of which [rest] then stays open. */
async function takePart(owner, t, key, { cents, rest }) {
  await owner.step('takes the part of ' + key, async (app) => {
    await openMovement(app, t, cents);
    await app.tap(numberOf(key));
    await app.see(t('bankReviewRestOpen', { amount: money(rest, t.language) }));
    await app.tap(t('bankReviewConfirmPartial', { amount: money(cents, t.language) }));
    await app.see(t('bankLineMatched', { number: numberOf(key) }));
  });
}

/** Finds the money of the credit note [key] that went back: its movement of [cents] names it, so the refund recorded for it is chosen. */
async function findRefund(owner, t, key, cents) {
  await owner.step('finds the ' + money(cents, t.language) + ' paid back for ' + key, async (app) => {
    await openMovement(app, t, -cents);
    await app.see(t('bankSplitReviewTitle'));
    await app.tap(t('bankOutConfirmRefund', { amount: money(cents, t.language), number: numberOf(key) }));
    await app.see(t('bankLineRefund', { number: numberOf(key) }));
  });
}

/** Confirms at once the payments of the two invoices [keys], which name their invoices and have their amounts. */
async function confirmSure(owner, t, keys, paid) {
  await owner.step('confirms ' + keys.join(' and ') + ', which name their invoices and have their amounts', async (app) => {
    const confirm = t('bankSureConfirm', { count: 2, total: money(sum(keys.map((key) => paid[key])), t.language) });
    await app.tap(confirm);
    await app.see(t('bankBatchTitle'));
    await app.tap(confirm); // the question's own button says the same
    for (const key of keys) await app.see(t('bankLineMatched', { number: numberOf(key) }));
  });
}

/** Sets the movement of [cents] aside as [kind], which is how a movement ends that pays no invoice and no bill. */
async function setAside(owner, t, what, { cents, kind, note }) {
  await owner.step('sets ' + what + ' aside', async (app) => {
    await openMovement(app, t, cents);
    await app.tap(t('bankNotInvoice'));
    await app.tap(t('bankSetAsideAction'));
    await app.see(t('bankSetAsideTitle'));
    await app.choose(t('bankSetAsideKindLabel'), t(kind));
    await app.fill(t('bankSetAsideNoteLabel'), note);
    await app.tap(t('bankSetAsideAction'));
    // what is still to be clarified stays on the list with its note; anything else is said to be set aside
    await app.see(kind === 'bankSetAsideKindToClarify' ? note : t('bankLineSetAside', { kind: t(kind) }));
  });
}

/** What the movements [lines] come to, by what they are. */
const amountsOf = (lines) => Object.fromEntries(lines.map(({ text, amount }) => [text, amount]));

/** 10 February: reads the statement of 1 to 10 February and gives each of its seven movements its end. */
export async function settleByTenth(owner, t) {
  const say = (cents) => money(cents, t.language);
  const paid = amountsOf(paidByTenth());
  await startOver(owner, t); // the page of the bank does not know the invoices and bills yet
  await readFile(owner, t, paidByTenth(), 1);
  await confirmSure(owner, t, ['F1', 'F2'], paid);
  // No provider is connected, so the app knows no payout. It takes the movement as the payment of F3 and books what is
  // missing as a fee that was kept.
  await owner.step('pays F3 with the payout and books the fee that was kept', async (app) => {
    const fee = say(ONLINE.F3 - paid[PAYOUT]);
    await openMovement(app, t, paid[PAYOUT]);
    await app.tap(numberOf('F3'));
    await app.set(t('bankFeeKept', { amount: fee }), true);
    await app.tap(t('bankFeePay', { count: 1, fee, what: '' }).trim());
    await app.see(t('bankLineMatched', { number: numberOf('F3') }));
  });
  await payBill(owner, t, 'B0');
  await payBill(owner, t, 'B1');
  await takePart(owner, t, 'F4', { cents: paid[PART], rest: totalsOf(SALES.F4).gross - paid[PART] });
  await owner.step('books the own money, which is no income', async (app) => {
    const what = t('acctKindOwnMoneyIn');
    await openMovement(app, t, paid[OWN_MONEY]);
    await app.tap(t('bankNotInvoice'));
    await app.tap(what);
    await app.see(t('bankOwnMoneyBody'));
    await app.tap(t('bankEndsBook', { amount: say(paid[OWN_MONEY]), what }));
    await app.see(t('bankLineBookedAs', { what }));
  });
}

/** 19 February: reads the statement of 11 to 19 February and gives each of its five movements its end. */
export async function settleByNineteenth(owner, t) {
  const lines = paidBetween(11, 19);
  const paid = amountsOf(lines);
  await startOver(owner, t);
  await readFile(owner, t, lines, 2);
  await confirmSure(owner, t, ['F5', 'F9'], paid);
  await payBill(owner, t, 'B2');
  await findRefund(owner, t, 'A1', -paid[BACK]);
  // F7 and F8 were recorded as paid on their own days. The app finds the two payments that this money comes from, and what
  // is missing is the fee the provider kept.
  await owner.step('finds the payments of F7 and F8 in the payout and books the fee that was kept', async (app) => {
    const say = (cents) => money(cents, t.language);
    const whole = ONLINE.F7 + ONLINE.F8;
    await openMovement(app, t, paid[PAYOUT_2]);
    await app.see(t('bankServicePayoutTitle'));
    await app.see(t('bankServicePayoutFits'));
    for (const key of ['F7', 'F8']) await app.see(numberOf(key) + ' · ' + say(ONLINE[key]));
    await app.see(t('bankTillCardsSum', { chosen: say(whole), paid: say(paid[PAYOUT_2]) }));
    await app.set(t('bankServicePayoutFee', { amount: say(whole - paid[PAYOUT_2]) }), true);
    await app.tap(t('bankServicePayoutMatch'));
    await app.see(t('bankServicePayoutLine', { count: 2 }));
  });
}

/**
 * 28 February: reads the statement of 20 to 28 February, which ends at the balance of the paper, and gives each of its
 * eight movements its end. The money nobody knows stays to be clarified.
 */
export async function settleByMonthEnd(owner, t) {
  const lines = paidBetween(20, 28);
  const paid = amountsOf(lines);
  await startOver(owner, t);
  await readFile(owner, t, lines, 3);
  await takePart(owner, t, 'F4', { cents: paid[REST], rest: LEFT.givenUp.F4 });
  await takePart(owner, t, 'F6', { cents: paid[F6_PART], rest: LEFT.customers.F6 });
  await findRefund(owner, t, 'A2', -paid[CARD_BACK]);
  await findRefund(owner, t, 'A3', -paid[BACK_1]);
  await findRefund(owner, t, 'A3', -paid[BACK_2]);
  await payBill(owner, t, 'B3', { gross: -paid[B3_PAID] });
  await owner.step('books the charges of the bank as a cost without VAT', async (app) => {
    const what = t('expenseCategoryBankCharges');
    await openMovement(app, t, paid[CHARGES]);
    await app.tap(t('bankNotInvoice'));
    await app.tap(t('bankEndsBook', { amount: money(-paid[CHARGES], t.language), what }));
    await app.see(t('bankLineBookedAs', { what }));
  });
  await setAside(owner, t, 'the money of M. Lambert', { cents: paid[UNKNOWN], kind: 'bankSetAsideKindToClarify', note: 'M. Lambert, inconnu' });
  await owner.step('sees one movement to be clarified in this statement and none in the one before', async (app) => {
    await app.see(t('bankStatementCounts', { count: lines.length, open: 1 }));
    await app.see(t('bankStatementCounts', { count: paidBetween(11, 19).length, open: 0 }));
  });
}

/** Compares what customers paid in February up to [day] with the paper. */
export async function expectReceived(owner, t, day) {
  await startOver(owner, t);
  await owner.step('reads what customers paid by ' + february(day), async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.see(fixedWords(t('invoicingReceivedIn')));
    await app.see(money(receivedBy(day), t.language));
  });
}

/** Compares what is left open of F4 on 10 February with the paper. */
export async function expectOpenByTenth(owner, t) {
  const part = BANK.find(({ text }) => text === PART).amount;
  await expectReceived(owner, t, 10);
  await owner.step('opens F4', async (app) => {
    await app.tap(SALES.F4.who);
    await app.tap(numberOf('F4'));
  });
  const settled = fixedWords(t('invoicePagePartSettled'));
  await owner.expectAmount(settled, part, { before: true });
  await owner.expectAmount(settled, totalsOf(SALES.F4).gross - part);
}

/** Compares what is open at the end of the month with the paper: what customers paid and still owe, and what the supplier waits for. */
export async function expectOpenAtMonthEnd(owner, t) {
  await expectReceived(owner, t, 28);
  await owner.step('reads what customers still owe', (app) => app.see(money(sum(Object.values(LEFT.customers)), t.language)));
  await owner.step('reads what the supplier waits for', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
    await app.see(money(LEFT.suppliers.B4, t.language));
  });
}
