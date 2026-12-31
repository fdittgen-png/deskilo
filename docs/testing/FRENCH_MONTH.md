<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# A French month through the screens

An invented business, "Atelier des Deux Rives" in Lyon, registered for VAT and without a till, goes through February 2027.
Its figures were worked out on paper first and are compared with what the app says. People, papers and amounts are made up.

**State: the paper is finished; the walk through the screens goes from 1 to 10 February.** Read from the screens as they stand
here: the set-up, 1 February, and F1 to F3 with their amounts before VAT, their VAT and their totals. The steps from F4 to
10 February are written and have not been walked yet. No figure has been read from a printed paper, a VAT return or an
accounting file yet.

The figures stand in `tool/web/walk/french_month.mjs`; `node tool/web/walk/run_test.mjs` works them out from the documents and
the bank account and compares them. A figure is not changed because the app says another one.

## What is sold

| Paper | February | Customer | What | Before VAT | VAT | Total |
|---|---|---|---|---|---|---|
| F1 | 1 | Ana Morel | month, full | 240.00 | 48.00 | 288.00 |
| F2 | 1 | Basile Roche | month, full | 240.00 | 48.00 | 288.00 |
| F3 | 1 | Chloé Vidal | month, half | 130.00 | 26.00 | 156.00 |
| F4 | 1 | David Perrin | month, full | 240.00 | 48.00 | 288.00 |
| F5 | 5 | Studio Halte | room, 3 h at 25.00 | 75.00 | 15.00 | 90.00 |
| F6 | 9 | Éditions Marge | room, 4 h at 25.00 | 100.00 | 20.00 | 120.00 |
| F7 | 11 | Ana Morel | 2 books at 20.00; 3 mugs at 10.00 | 70.00 | 8.20 | 78.20 |
| F8 | 13 | Chloé Vidal | room, 2 h at 25.00 | 50.00 | 10.00 | 60.00 |
| A1 | 14 | Basile Roche | half of the month back | -120.00 | -24.00 | -144.00 |
| A2 | 15 | Chloé Vidal | room cancelled | -50.00 | -10.00 | -60.00 |
| F9 | 16 | Éditions Marge | 10 books at 20.00; room, 1 h at 25.00 | 225.00 | 16.00 | 241.00 |
| A3 | 19 | Éditions Marge | 4 books back | -80.00 | -4.40 | -84.40 |
| F10 | 26 | Chloé Vidal | 1 mug | 10.00 | 2.00 | 12.00 |
| | | | **Together** | **1,130.00** | **202.80** | **1,332.80** |

## What is bought

| Paper | February | Supplier | What | Before VAT | VAT | Total |
|---|---|---|---|---|---|---|
| B0 | 1 | Immobilière du Pont | rent | 500.00 | 100.00 | 600.00 |
| B1 | 2 | Livres du Quai | 10 books at 12.00; 10 mugs at 4.00 | 160.00 | 14.60 | 174.60 |
| B2 | 9 | Livres du Quai | 10 books at 12.00 | 120.00 | 6.60 | 126.60 |
| B3 | 16 | Livres du Quai | 5 books at 13.00, ordered at 12.00 | 65.00 | 3.58 | 68.58 |
| B3c | 19 | Livres du Quai | credit for the price | -5.00 | -0.28 | -5.28 |
| B4 | 23 | Livres du Quai | 5 mugs at 4.00 | 20.00 | 4.00 | 24.00 |
| | | | **Together** | **860.00** | **128.50** | **988.50** |

B3 is 5.00 above its order: it is to be held, and with its credit 63.30 is paid. The five books are worth 12.00 each after it.

## What the bank shows

| February | Movement | Amount | Balance |
|---|---|---|---|
| 1 | own money put in | 5,000.00 | 5,000.00 |
| 3 | F1 | 288.00 | 5,288.00 |
| 4 | F2 | 288.00 | 5,576.00 |
| 5 | payout 1 of the provider: F3 less its fee | 153.41 | 5,729.41 |
| 5 | B0, the rent | -600.00 | 5,129.41 |
| 9 | B1 | -174.60 | 4,954.81 |
| 10 | F4, a part | 100.00 | 5,054.81 |
| 12 | F5 | 90.00 | 5,144.81 |
| 16 | payout 2 of the provider: F7 and F8 less the fees | 135.63 | 5,280.44 |
| 16 | A1 paid back | -144.00 | 5,136.44 |
| 16 | B2 | -126.60 | 5,009.84 |
| 18 | F9 | 241.00 | 5,250.84 |
| 20 | F4, another part; the last 5.00 are given up | 183.00 | 5,433.84 |
| 20 | the provider takes the refund of F8 | -60.00 | 5,373.84 |
| 22 | A3 paid back, part 1 | -40.00 | 5,333.84 |
| 23 | M. Lambert, whom nobody knows | 45.00 | 5,378.84 |
| 23 | B3 less its credit | -63.30 | 5,315.54 |
| 24 | F6, a part | 40.00 | 5,355.54 |
| 25 | A3 paid back, part 2 | -44.40 | 5,311.14 |
| 28 | charges of the bank | -12.00 | 5,299.14 |

## What must come out

| Figure | On paper |
|---|---|
| Money at the bank | 5,299.14 |
| Open from customers | 92.00: F6 80.00, F10 12.00 |
| Given up | 5.00 on F4 |
| Open to suppliers | 24.00: B4 |
| Fees of the payment provider | 5.16: 2.59, 1.42 and 1.15 |
| Stock | 17 books and 11 mugs, 248.00 |
| Money nobody can assign | 45.00, in no return, named by the check of the month |
| VAT on services, due when the money comes | 171.84 |
| VAT on goods, due when they are delivered | 16.80: 8.00 at 20 % and 8.80 at 5.5 % |
| VAT to deduct | 128.50 |
| VAT to pay | 60.14 |

Three differences that are no fault:

- The VAT on services is added up payment by payment. Worked out from the sum of the money it is 171.83.
- The French return is filled in whole euros: it may say 60 where the paper says 60.14.
- On paper the credit notes have numbers of their own. The app may number them along with the invoices.

74.30 to pay would be a fault: that is the rule for a business that chose to pay the VAT on services with its invoices.

## The way through the screens

A program takes these steps, not a person: they say where a thing stands and what the page says, and nothing about how easily a
person finds it. The words are those of the French app. Under "read" stands what is compared with the paper.

Walked:

| February | Step | Where | Read |
|---|---|---|---|
| 1 | makes the business and chooses its day | the set-up; Réglages, the page for the date | the date on every page: 1 févr. 2027 |
| 1 | states address and VAT number | Finances, identity and VAT | the usual rates are in place |
| 1 | issues F1 to F3 | Ventes, Factures, Plus | before VAT, VAT, total, open amount, day |

Written, not walked yet:

| February | Step | Where | Read |
|---|---|---|---|
| 1 | issues F4 | as F1 | as F1 |
| 1 | adds the bank account | Finances, bank statements, Comptes bancaires | its name in the list |
| 1 | types B0 and approves it alone | Achats, Ajouter un achat / une dépense, Pas encore payé | VAT 100.00, total 600.00 |
| 2 | adds the book at 5.5 % and the mug at 20 % | Stock, the items | their names in the list |
| 2 | orders and receives B1, records its bill from the order | Achats, the orders | total 174.60 on the order and on the bill |
| 2 | looks at the stock | Stock, Valeur du stock | 10 books 120.00, 10 mugs 40.00, together 160.00 |
| 5 | issues F5: 3 hours at 25.00 | as F1 | as F1 |
| 9 | issues F6: 4 hours at 25.00 | as F1 | as F1 |
| 9 | orders and receives B2, records its bill | as B1 | total 126.60; 20 books 240.00, 10 mugs 40.00 |
| 10 | reads the statement of the bank in | Finances, bank statements, Importer un relevé | the closing balance: 5,054.81 |
| 10 | confirms F1 and F2 together | the statement | both are settled |
| 10 | pays F3 with the payout of 153.41 | the statement, the tick for a fee that was kept | the fee: 2.59; F3 is settled |
| 10 | pays B0 and B1 | the statement, the open bills | nothing of them stays open |
| 10 | takes the part of F4 | the statement | 100.00 paid, 188.00 open |
| 10 | sets the own money aside as Privé | the statement, Pas une facture | the movement needs nothing more |
| 10 | looks at what came in | Ventes, Factures | 832.00 received in February |

How the days and the money are taken:

- The money of 1 to 10 February is in one file of the bank (camt.053), read in on the 10th. Each movement keeps its own day, and
  the file states the balance before and after.
- No payment provider is connected. The app then has no payout of one: the movement of 153.41 is taken as the payment of F3, and
  the missing 2.59 are booked as a bank charge the bank kept. What the provider itself reports is no part of this walk.
- A movement that is set aside is in no account of the books. The own money of 5,000.00 is on the statement and in its balance;
  how it comes into the accounting file is looked at with that file.
- The bills B1 and B2 show their total; what they come to before VAT is read from the value of the stock.

## Questions for the accountant

- The fees of the payment provider and of the bank are taken without VAT here. Is that right for this provider and this bank?
- The rent carries VAT because the landlord charges it. Does the lease of the real business say so?
