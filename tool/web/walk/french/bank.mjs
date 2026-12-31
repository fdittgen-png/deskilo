// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: the bank. Its statement up to 10 February comes as a file of the bank (ISO 20022, camt.053), which
// states each movement on its own day and the balance before and after; then every movement is given its end.
import { BANK, BILLS, ONLINE, SALES, totalsOf } from '../french_month.mjs';
import { fixedWords } from '../guard.mjs';
import { invoiceNumber, money, open, reference, startOver } from '../ways.mjs';
import { REFERENCES } from './buying.mjs';
import { february } from './setup.mjs';

/** The name of the bank account in the app, by which the file names it too. */
export const ACCOUNT = 'Compte courant';

const NUMBERS = Object.fromEntries(['F1', 'F2', 'F3', 'F4', 'F5', 'F6'].map((key, i) => [key, invoiceNumber(i + 1, { day: february(1) })]));
const PAYOUT = 'payout 1 of the provider: F3 less its fee';
const RENT = 'B0, the rent';
const PART = 'F4, a part';
const OWN_MONEY = 'own money put in';

/** Who stands on the statement for each movement of french_month.mjs, and the words of the bank. The provider is made up. */
export const SAYS = {
  [OWN_MONEY]: ['Camille Rivet', 'Apport personnel'],
  F1: [SALES.F1.who, NUMBERS.F1 + ' ' + reference(NUMBERS.F1)],
  F2: [SALES.F2.who, NUMBERS.F2 + ' ' + reference(NUMBERS.F2)],
  [PAYOUT]: ['Paiement en ligne Rhône', 'Versement ' + NUMBERS.F3],
  [RENT]: [BILLS.B0.who, REFERENCES.B0],
  B1: [BILLS.B1.who, REFERENCES.B1],
  [PART]: [SALES.F4.who, 'Acompte ' + NUMBERS.F4],
};

/** The movements of french_month.mjs from 1 to 10 February. */
export const paidByTenth = () => BANK.filter(({ day }) => day <= 10);

const xml = (text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;');
const amountOf = (cents) => '<Amt Ccy="EUR">' + (Math.abs(cents) / 100).toFixed(2) + '</Amt><CdtDbtInd>' + (cents < 0 ? 'DBIT' : 'CRDT') + '</CdtDbtInd>';
const dayOf = (day) => '<Dt>' + february(day) + '</Dt>';
const balance = (code, cents, day) =>
  '<Bal><Tp><CdOrPrtry><Cd>' + code + '</Cd></CdOrPrtry></Tp>' + amountOf(cents) + '<Dt>' + dayOf(day) + '</Dt></Bal>';

/** The file of the bank with [lines] for the account named [account], which was empty before the first of them. */
export function statementOf(lines, { account }) {
  const entries = lines.map(({ day, text, amount }, i) => {
    const [who, words] = SAYS[text];
    const party = amount < 0 ? 'Cdtr' : 'Dbtr';
    return '<Ntry>' + amountOf(amount) + '<Sts><Cd>BOOK</Cd></Sts><BookgDt>' + dayOf(day) + '</BookgDt><ValDt>' + dayOf(day)
      + '</ValDt><AcctSvcrRef>FEV-' + day + '-' + i + '</AcctSvcrRef><NtryDtls><TxDtls><RltdPties><' + party + '><Nm>' + xml(who)
      + '</Nm></' + party + '></RltdPties><RmtInf><Ustrd>' + xml(words) + '</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>';
  });
  const closing = lines.reduce((all, { amount }) => all + amount, 0);
  return '<?xml version="1.0" encoding="UTF-8"?>\n<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08"><BkToCstmrStmt>'
    + '<GrpHdr><MsgId>FEV-1</MsgId><CreDtTm>' + february(lines.at(-1).day) + 'T18:00:00</CreDtTm></GrpHdr><Stmt><Id>2027-02-A</Id>'
    + '<Acct><Id><Othr><Id>' + xml(account) + '</Id></Othr></Id><Ccy>EUR</Ccy></Acct>' + balance('OPBD', 0, lines[0].day)
    + balance('CLBD', closing, lines.at(-1).day) + entries.join('') + '</Stmt></BkToCstmrStmt></Document>\n';
}

/** Reads the file of the bank in and compares the balance the app comes to with the paper. */
async function readFile(owner, t, lines) {
  const plain = (text) => text.replace(/\s+/g, ' ');
  await owner.step('hands the file of the bank over', async (app) => {
    await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
    await app.upload(t('bankImportAction'), 'releve-fevrier.xml', statementOf(lines, { account: ACCOUNT }));
    await app.see(t('bankPreviewClosing'));
    const unknown = plain(t('bankPreviewAccountUnknown', { account: ACCOUNT }));
    if ((await app.words()).some((line) => plain(line).includes(unknown))) await app.choose(t('bankPreviewAccount'), ACCOUNT);
  });
  const closing = lines.reduce((all, { amount }) => all + amount, 0);
  await owner.expectAmount(t('bankPreviewClosing'), closing);
  await owner.step('reads its ' + lines.length + ' movements in', async (app) => {
    await app.tap(t('bankPreviewImport', { count: lines.length }));
    await app.see(t('bankImported', { created: lines.length }).split(',')[0]);
    await app.see(t('bankCheckAddsUp'));
  });
  await owner.expectAmount(t('bankCheckSum').split('{movements}')[1].split('{closing}')[0].trim(), closing); // "= fin"
}

/** Opens the movement of [cents]; its row starts with the amount and the day. */
const openMovement = (app, t, cents) => app.tap(money(cents, t.language) + ' ·');

/** Pays the bill [key] with the movement that left the account for it, and reads that nothing of it stays open. */
async function payBill(owner, t, key) {
  const { gross } = totalsOf(BILLS[key]);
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

/** 10 February: reads the statement of 1 to 10 February and gives each of its seven movements its end. */
export async function settleByTenth(owner, t) {
  const say = (cents) => money(cents, t.language);
  const paid = Object.fromEntries(paidByTenth().map(({ text, amount }) => [text, amount]));
  await startOver(owner, t); // the page of the bank does not know the invoices and bills yet
  await readFile(owner, t, paidByTenth());
  await owner.step('confirms F1 and F2, which name their invoices and have their amounts', async (app) => {
    const confirm = t('bankSureConfirm', { count: 2, total: say(paid.F1 + paid.F2) });
    await app.tap(confirm);
    await app.see(t('bankBatchTitle'));
    await app.tap(confirm); // the question's own button says the same
    for (const key of ['F1', 'F2']) await app.see(t('bankLineMatched', { number: NUMBERS[key] }));
  });
  // No provider is connected, so the app knows no payout. It takes the movement as the payment of F3 and books what is
  // missing as a fee that was kept.
  await owner.step('pays F3 with the payout and books the fee that was kept', async (app) => {
    const fee = say(ONLINE.F3 - paid[PAYOUT]);
    await openMovement(app, t, paid[PAYOUT]);
    await app.tap(NUMBERS.F3);
    await app.set(t('bankFeeKept', { amount: fee }), true);
    await app.tap(t('bankFeePay', { count: 1, fee, what: '' }).trim());
    await app.see(t('bankLineMatched', { number: NUMBERS.F3 }));
  });
  await payBill(owner, t, 'B0');
  await payBill(owner, t, 'B1');
  await owner.step('takes the part of F4', async (app) => {
    await openMovement(app, t, paid[PART]);
    await app.tap(NUMBERS.F4);
    await app.see(t('bankReviewRestOpen', { amount: say(totalsOf(SALES.F4).gross - paid[PART]) }));
    await app.tap(t('bankReviewConfirmPartial', { amount: say(paid[PART]) }));
    await app.see(t('bankLineMatched', { number: NUMBERS.F4 }));
  });
  await owner.step('sets the own money aside, which is no income', async (app) => {
    await openMovement(app, t, paid[OWN_MONEY]);
    await app.tap(t('bankNotInvoice'));
    await app.tap(t('bankSetAsideAction'));
    await app.see(t('bankSetAsideTitle'));
    await app.choose(t('bankSetAsideKindLabel'), t('bankSetAsideKindPrivate'));
    await app.fill(t('bankSetAsideNoteLabel'), 'Apport de la propriétaire');
    await app.tap(t('bankSetAsideAction'));
    await app.see(t('bankLineSetAside', { kind: t('bankSetAsideKindPrivate') }));
  });
}

/** Compares what is left open of F4 with the paper, and what came in from customers by 10 February. */
export async function expectOpenByTenth(owner, t) {
  const part = BANK.find(({ text }) => text === PART).amount;
  await startOver(owner, t);
  await owner.step('reads what customers paid in February', async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.see(fixedWords(t('invoicingReceivedIn')));
    await app.see(money(paidByTenth().reduce((all, { services = 0 }) => all + services, 0), t.language));
  });
  await owner.step('opens F4', async (app) => {
    await app.tap(SALES.F4.who);
    await app.tap(NUMBERS.F4);
  });
  const settled = fixedWords(t('invoicePagePartSettled'));
  await owner.expectAmount(settled, part, { before: true });
  await owner.expectAmount(settled, totalsOf(SALES.F4).gross - part);
}
