// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A French business goes through February 2027 on the screens, day by day, in the French app. Its papers and figures are
// in french_month.mjs, what was found on the way in docs/testing/FRENCH_MONTH.md. The month needs one database, so it is
// one journey, whose pieces are in french/.
import { sellTheMonth } from '../french/sales.mjs';
import { setUp } from '../french/setup.mjs';

export default {
  name: 'french_month',
  language: 'fr',
  people: ['owner'],
  async run({ owner, t }) {
    await setUp(owner, t);
    await sellTheMonth(owner, t); // 1 February
  },
};
