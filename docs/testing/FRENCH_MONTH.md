<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# A French month through the screens

An invented business, "Atelier des Deux Rives" in Lyon, registered for VAT and without a till, goes through February 2027.
Its figures were worked out on paper first and are compared with what the app says. People, papers and amounts are made up.

**State: the paper is finished and the whole month is walked, from 1 to 28 February with the VAT return and the accounting
file.** Every figure equals the paper, but for the 2.57 of fees named below. No figure is read from a printed paper.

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
| 1 | states its legal form (EI) and its registration number | the same page | the accounting file of the 28th carries the number in its name, and the chart suggests 108000 for own money |
| 1 | issues F1 to F4 | Ventes, Factures, Plus | before VAT, VAT, total, open amount, day |
| 1 | adds the bank account | Finances, bank statements, Comptes bancaires | its name in the list |
| 1 | types B0 and approves it alone | Achats, Ajouter un achat / une dépense, Pas encore payé | VAT 100.00, total 600.00 |
| 5, 9 | issues F5 and F6: 3 and 4 hours at 25.00 | as F1 | before VAT, total, open amount, day |
| 9 | orders and receives B2, records its bill from the order | Achats, the orders | total 126.60 on the order and on the bill |
| 10 | reads the statement of the bank in | Finances, bank statements, Importer un relevé | the closing balance: 5,054.81 |
| 10 | confirms F1 and F2 together | the statement | both are settled |
| 10 | pays F3 with the payout of 153.41 | the statement, the tick for a fee that was kept | the fee: 2.59; F3 is settled |
| 10 | pays B0 and B1 | the statement, the open bills | nothing of them stays open |
| 10 | takes the part of F4 | the statement | 100.00 paid, 188.00 open |
| 10 | books the own money as Apport personnel | the statement, Pas une facture | the movement needs nothing more |
| 10 | looks at what came in | Ventes, Factures | 832.00 received in February |
| 2 | adds the book at 5.5 % and the mug at 20 %, each with its rate named | Stock, Articles | their names in the list |
| 2 | orders and receives B1, records its bill from the order | Achats, the orders | total 174.60 on the order and on the bill |
| 2, 9 | looks at the stock | Stock, Rapports, Valeur du stock | 10 books and 10 mugs, 160.00; then 20 books, 280.00 |
| 5, 9 | reads the VAT of F5 and F6 | the check of the invoice | 15.00 and 20.00 |
| 11 | issues F7: goods, chosen under Vendu depuis le stock | the details of the line | 70.00, 8.20, 78.20; 18 books and 7 mugs left, 244.00 |
| 11, 13 | records that F7 and F8 were paid by card | the invoice, Paiement reçu | paid in full |
| 13 | issues F8: 2 hours at 25.00 | as F1 | as F1 |
| 14 | credits half of F2 to Basile (A1) | the invoice, Plus, Émettre un avoir | 120.00, 24.00, to pay back 144.00 |
| 15 | credits F8 (A2) | as A1 | 50.00, 10.00, to pay back 60.00 |
| 16 | pays A1 back | the credit note, Rembourser | 144.00 |
| 16 | issues F9: 10 books and an hour of the room | as F7 | 225.00, 16.00, 241.00 |
| 16 | orders and receives B3, types its bill at 68.58 | the order | VAT 3.58; held, as 60.00 before VAT was accepted; 13 books and 7 mugs, 184.00 |
| 19 | reads the second statement in | as on the 10th | the closing balance: 5,250.84 |
| 19 | confirms F5 and F9 together, pays B2, finds the money paid back for A1 | the statement | all are settled |
| 19 | credits 4 books of F9 (A3), which go back to their place | as A1 | 80.00, 4.40, to pay back 84.40; 17 books and 7 mugs, 232.00 |
| 19 | looks at what came in and what is open | Ventes, Factures | 1,301.20 received in February; 308.00 open: F4 188.00, F6 120.00 |

Walked once with these readings and left out since, to save time: the stock on 2, 11 and 19 February and what was open on the 19th.
The stock of the 16th and of the 28th, and what is open on the 28th, hold the same papers.

From the second half of the month:

| February | Step | Where | Read |
|---|---|---|---|
| 19 | sets the payout for F7 and F8 aside as À éclaircir | the statement, Pas une facture | see "What was found" |
| 19 | records the supplier's credit B3c for the price, 5.00 before VAT, and applies it | Achats, Ajouter, Avoir d'un fournisseur | 5.28; 63.30 left of B3, no longer held; no book goes back |
| 23 | records the 60.00 of A2 paid back on the 20th, and 40.00 of A3 on the 22nd | the credit note, Rembourser, Montant and Jour | what is owed: 60.00, then 84.40 |
| 23 | orders and receives B4, records its bill from the order | as B2 | total 24.00 |
| 26 | issues F10: 1 mug | as F7 | 10.00, 2.00, 12.00 |
| 26 | records the rest of A3 paid back on the 25th | as on the 23rd | what is owed: 44.40 |
| 28 | reads the third statement in | as on the 10th | the closing balance: 5,299.14 |
| 28 | takes the parts of F4 and F6 | the statement | 5.00 and 80.00 stay open |
| 28 | finds the three movements paid back for A2 and A3 | the statement | each names its credit note |
| 28 | pays B3 less its credit | the statement | 63.30; nothing stays open |
| 28 | books the charges of the bank | the statement, Pas une facture, Comptabiliser | Frais bancaires, 12.00 |
| 28 | sets the 45.00 of M. Lambert aside as À éclaircir | the statement, Pas une facture | one movement to be clarified in this statement and one in the one before |
| 28 | gives up the last of F4 and accepts it alone | the invoice, Plus, Passer le reste en perte; the page of requests | 5.00 |
| 28 | looks at the stock | Stock, Rapports, Valeur du stock | 17 books and 11 mugs, 248.00 |
| 28 | looks at what is open | Ventes, Factures; Achats | 1,524.20 received; 92.00 open; 24.00 to the supplier |
| 28 | prepares the VAT return | Finances, Déclaration de TVA, Préparer | 1,059.16 before VAT; VAT 179.84 at 20 % and 8.80 at 5.5 %; to pay 60.14 |
| 28 | adds the account 627000 and gives it to the charges of the bank | Finances, Comptabilité, Comptes, Types d’écriture | the charges stand on it from the first day |
| 28 | has the accounting file made | Finances, Comptabilité, Journaux et export, FEC | every entry balances; the sums below |

How the days and the money are taken:

- The money of 1 to 10 February is in one file of the bank (camt.053), read in on the 10th. Each movement keeps its own day, and
  the file states the balance before and after.
- No payment provider is connected. The app then has no payout of one: the movement of 153.41 is taken as the payment of F3, and
  the missing 2.59 are booked as a bank charge the bank kept. What the provider itself reports is no part of this walk.
- A movement that is set aside is in no account of the books, and the page says so. The own money of 5,000.00 is not set aside
  but booked, as Apport personnel, and stands in the accounting file.
- What was paid back is recorded on the 23rd and the 26th under the day the money went, and the last 5.00 of F4 are given up on the
  28th, when its last money is read in; on paper that is the 20th.
- The money of 11 to 19 February is in a second file, which begins with the 5,054.81 of the first one.
- What F7 and F8 brought is recorded by hand on the day the customer paid, as a payment by card. So F8 is paid when it is
  credited, and the app says that its 60.00 are to be paid back.
- Basile's half month goes back as a credit note for 0.5 of the one month on F2, with the reason in words of its own. F2 has one
  line, and the credit note keeps its rate and names the invoice it corrects. He has no contract in the app that could end.
- A3 is issued after F9 is found on the statement: F9 was paid on the 18th, the books come back on the 19th.
- The bills B1 and B2 show their total; what they come to before VAT is read from the value of the stock.

The accounting file (FEC) is of the year, which holds February alone. The app checks it against its own import contract before it
saves it; the walk reads it again and keeps it with the run (`browser-walk-traces-…-french_month`). From the paper follow:

| Accounts | Expected |
|---|---|
| Sales (70) | 1,130.00 |
| VAT on sales (4457), due and not due yet, less the 0.83 in the 5.00 given up | 201.97 |
| Purchases, costs and stock (6 and 3), without the two lines below | 860.00 |
| VAT to deduct (4456) | 128.50 |
| Given up (654): 5.00 less its VAT, which is due only when the money comes and so never was | 4.17 |
| Charges (627): the fee of F3 and the bank | 14.59 |
| Bank (512): 5,299.14 less 45.00, and 2.57 more | 5,256.71 |

The bank's account in the file is not the balance of the bank: the 45.00 nobody knows are set aside, and the 2.57 the provider
kept of F7 and F8 are missing as a cost. These lines are the accountant's work at the end of the month.

One difference between the paper and the books stays open, with an issue of its own:

| What | On paper | In the books | Issue |
|---|---|---|---|
| Fees of the payment provider | 5.16 | 2.59; the 2.57 of F7 and F8 are missing | second branch of #5845 |

The 45.00 of M. Lambert are no difference: nobody knows yet what they are, on paper either.

**Open, for a person:** the tax office's own program, "Test Compta Demat", has not read the file. Take the file named
`…FEC20271231.txt` out of the run and have that program check it. The two checks here do not replace it.

What a person has to look at:

- A new item begins with the VAT rate of the item made last. After a book at 5.5 % the mug starts at 5.5 % as well, and its order
  comes to 168.80 instead of 174.60. The rate is to be chosen for every item.

What was found on the way:

- The form for a supplier's credit note took back a quantity of goods only. Since #5844 a credit for the price alone, as B3c, is
  typed as its amount, and no book goes back.
- The accounting file was refused for a registration number the business had entered: only the copy on its last invoice was read,
  and that copy never changes. The file now takes the number the business states, where that invoice names none (#5752).
- The accounts were called ready (Prêt) while the accounting file waited for one of them. The step now says À faire, and opens at the
  kind of entry that has none (#5752).
- The charges of the bank stood on the account for supplies (606000), among all other costs, and no page let a person name another
  account for them. They are a kind of entry of their own now, Frais bancaires. The chart the app suggests for France still names no
  account for them: a person adds 627000.
- The making of the file asked the server for the closed periods although that function was off, and the server refused. It is no
  longer asked (#5752).
- All other costs share one account, whatever their category: the rent stands on 606000 and belongs on 613200. The accountant moves it.
- A payout of a provider that is not connected cannot be found for payments recorded by hand. The movement of 135.63 is set aside
  to be clarified, and the fees in it, 2.57, are not in the books. A movement set aside is
  booked nowhere (`lib/features/money/presentation/widgets/bank_line_ends.dart`): money in can become a payment, an income, a payout
  of a connected provider or an open invoice, and none of these is a fee kept from payments that are recorded already. So the fees in
  the books are 2.59 and not 5.16.
- Own money put in had no end of its own at the bank and was set aside as Privé, which books nothing. Since #5845 it is booked. The
  chart suggests its account only to a business that stated its legal form.
- The walk has no way to read a PDF. F1 and A1 are compared with the words of the page: number, amounts before VAT, VAT and total, for
  F1 the day as well. Whether the printed papers carry the VAT number, the rate and, on A1, the number of F2 is for a person to look at.
- The 40.00 of F6 name their invoice, and 40.00 were paid back for A3 two days before. The app asks first whether that payment came
  back, with it chosen; "Décider autrement" leads on to the invoice. Nothing is booked without a reason typed in. The better order is
  the invoice first (second branch of #5845).
- The comparison of a bill with its order showed the code of the unit, "10 piece". It says "10 pièces" now, as the other pages do.

## Found without the guide

The list asked for in #5752. A program takes the steps, so it cannot tell how long a person looks for something; what it can tell is
where a page leads on and where it does not. Looked at on 1 January 2027, on the state of the pull request that brought this section.

| Task | The page leads there | What a person may miss |
|---|---|---|
| Sales, credit notes, payments, money paid back | yes | nothing found |
| Orders, goods received, supplier's bill | yes | the rate of a new article starts as the one made last |
| Supplier's credit for the price | yes | nothing found |
| Statement of the bank | yes | F6: the app first asks whether money came back; "Décider autrement" leads on |
| Own money | yes, under Pas une facture | it waits for an account in the books when the legal form is not stated |
| VAT return | yes | its line Totaux names the sales before VAT beside the VAT that is left to pay, 60.14, not the VAT on the sales, 188.64 |
| Accounting file | yes, each refusal names its page | legal form and registration number are asked for only here; better stated on the first day. Nothing says that the charges of the bank need an account of their own, nor that the rent stands among the supplies |

## Questions for the accountant

- The fees of the payment provider and of the bank are taken without VAT here. Is that right for this provider and this bank?
- The rent carries VAT because the landlord charges it. Does the lease of the real business say so?
