// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A French business goes through February 2027 on the screens, day by day, in the French app. Its papers and figures are
// in french_month.mjs, what was found on the way in docs/testing/FRENCH_MONTH.md. The month needs one database, so it is
// one journey, whose pieces are in french/.
import { ACCOUNT, expectOpenByNineteenth, expectOpenByTenth, settleByNineteenth, settleByTenth } from '../french/bank.mjs';
import { addGoods, buyGoods, creditThePrice, expectStock, openForGoods, recordRent } from '../french/buying.mjs';
import { creditSale, issueSale, payCreditBack, sellTheMonth, sellTheRoom, takeCard } from '../french/sales.mjs';
import { february, setUp } from '../french/setup.mjs';
import { addBankAccount, chooseDay } from '../ways.mjs';

export default {
  name: 'french_month',
  language: 'fr',
  people: ['owner'],
  async run({ owner, t }) {
    await setUp(owner, t); // 1 February
    await openForGoods(owner, t);
    await sellTheMonth(owner, t);
    await addBankAccount(owner, t, ACCOUNT);
    await recordRent(owner, t);
    await chooseDay(owner, t, february(2));
    await addGoods(owner, t);
    await buyGoods(owner, t, 'B1');
    await expectStock(owner, t, { book: 10, mug: 10 });
    await chooseDay(owner, t, february(5));
    await sellTheRoom(owner, t, 'F5');
    await chooseDay(owner, t, february(9));
    await sellTheRoom(owner, t, 'F6');
    await buyGoods(owner, t, 'B2');
    await expectStock(owner, t, { book: 20, mug: 10 });
    await chooseDay(owner, t, february(10));
    await settleByTenth(owner, t); // the statement holds the money of 1 to 10 February, each movement on its day
    await expectOpenByTenth(owner, t);
    await chooseDay(owner, t, february(11));
    await issueSale(owner, t, 'F7');
    await takeCard(owner, t, 'F7');
    await expectStock(owner, t, { book: 18, mug: 7 });
    await chooseDay(owner, t, february(13));
    await issueSale(owner, t, 'F8');
    await takeCard(owner, t, 'F8');
    await chooseDay(owner, t, february(14));
    await creditSale(owner, t, 'A1'); // Basile leaves: half of his month
    await chooseDay(owner, t, february(15));
    await creditSale(owner, t, 'A2');
    await chooseDay(owner, t, february(16));
    await payCreditBack(owner, t, 'A1');
    await issueSale(owner, t, 'F9');
    await buyGoods(owner, t, 'B3', { held: true });
    await expectStock(owner, t, { book: 13, mug: 7 });
    await chooseDay(owner, t, february(19));
    await settleByNineteenth(owner, t); // the statement of 11 to 19 February; F9 is paid before its books come back
    await creditSale(owner, t, 'A3');
    await expectStock(owner, t, { book: 17, mug: 7 });
    await creditThePrice(owner, t);
    await expectOpenByNineteenth(owner, t);
  },
};
