// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A French business goes through February 2027 on the screens, day by day, in the French app. Its papers and figures are
// in french_month.mjs, what was found on the way in docs/testing/FRENCH_MONTH.md. The month needs one database, so it is
// one journey, whose pieces are in french/.
import { ACCOUNT, expectOpenByTenth, settleByTenth } from '../french/bank.mjs';
import { addGoods, buyGoods, expectStock, openForGoods, recordRent } from '../french/buying.mjs';
import { sellTheMonth, sellTheRoom } from '../french/sales.mjs';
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
    await sellTheRoom(owner, t, 'F5', 5);
    await chooseDay(owner, t, february(9));
    await sellTheRoom(owner, t, 'F6', 6);
    await buyGoods(owner, t, 'B2');
    await expectStock(owner, t, { book: 20, mug: 10 });
    await chooseDay(owner, t, february(10));
    await settleByTenth(owner, t); // the statement holds the money of 1 to 10 February, each movement on its day
    await expectOpenByTenth(owner, t);
  },
};
