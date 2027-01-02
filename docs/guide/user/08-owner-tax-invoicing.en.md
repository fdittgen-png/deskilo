<!-- anchor: user.invoicing.overview -->
## Tax, invoicing and accounting

For owners and billing administrators: who you are as a seller, how VAT is handled, where e-invoices go, how your documents look, and the monthly rhythm of issuing, sending and chasing invoices.

> **Careful** DesKilo prints what you declare and checks that the required details are present. It does not certify your invoices, your VAT treatment or your books. Whenever a section below says "confirm with your accountant", please do.

In this chapter:
- What the app issues itself, and what stays with your accountant
- Your legal identity and the mentions printed on every invoice
- VAT: regime, number, rates, groups and the periodic declaration
- E-invoicing: where the machine-readable invoice is sent
- The invoice PDF template and the report editor
- Issuing and closing a month: the Invoicing screen, invoicing the month, one invoice and one customer, payments and credit notes, the month-close wizard, regrouping, shared expenses
- Payment reminders
- The invoice register, accounting exports and business analytics

<!-- anchor: user.invoicing.scope -->
### What the app issues, and what stays with your accountant

**Audience:** Owner · Billing administrator

You want to know, before you rely on it, which invoices DesKilo issues itself and which you still issue with your accountant. This is the scope of this version.

| Situation | In the app | Outside the app |
|---|---|---|
| A space in the European Union, the United Kingdom, Switzerland or Canada, whether it charges VAT or not | Invoices issued, numbered, sent and followed up | — |
| A desk, an office or a room, whoever the customer is, also abroad | Issued with your VAT: the place of supply is the building | — |
| Work on a building or land abroad, for a business | Issued without VAT, once you have confirmed that the customer owes it there | Private customers, and a VAT registration abroad, with your tax adviser |
| A space in another country | Bookings, statements and payments | The invoices, with your accountant |
| Goods sold to a customer abroad, by a business in France or Germany | Issued without VAT when [every condition](help:user.money.goods-abroad) is met | The cases that are refused, with your accountant |
| A general service to a business in another EU country | Issued without VAT (reverse charge), once its VAT number was found valid | The invoice without that check, with your accountant |
| Exempt buyer | Recorded on the member | The invoices, with your accountant |
| E-invoicing | The EN 16931 file, posted to the platform you configure | The choice of platform and what the national scheme asks of you |
| Accounting | Exports rebuilt from invoices and payments | The ledger, the closing and the accounts |
| VAT return | The figures, computed from invoices and payments | Filing it with the tax authority |

**Good to know**

- E-invoicing has three steps: DesKilo produces the structured invoice; the connector posts it to your platform; the platform carries it to the customer and the authority under the national scheme. A valid file is only the first step.
- In France, only a registered platform (plateforme agréée) can carry invoices under the reform, and DesKilo is not one: configure the platform you choose. Every business concerned must be able to receive e-invoices from 1 September 2026; small and medium businesses and micro-businesses must issue them from 1 September 2027.
- DesKilo keeps no double-entry ledger: your accountant completes the exported files.
- This table changes with the app. When a line moves into the app, this section says so.

**See also:** [Issue an invoice](help:user.invoicing.new-invoice) · [The e-invoicing platform](help:user.money.einvoice.overview) · [Accounting exports](help:user.invoicing.accounting-export) · [VAT regime](help:user.money.vat.regime)

<!-- anchor: user.money.legal.identity -->
### Your legal identity

**Audience:** Owner

You want your invoices to name you correctly: who you are, how you are registered and how you charge VAT.

**Steps**

1. Open [Workspace](app:/workspace-settings?section=payments) and tap **Legal identity & e-invoicing**, or go straight to [Legal identity & e-invoicing](app:/legal-identity).
2. Work from the top: the VAT regime first, then the identifiers, the address and the **Invoice mentions**.
3. Tap **Save**: it stays in view under the page, and is offered once something changed. On a wide window each section's name stands beside its fields.

**Good to know**

- The screen shows only the fields your VAT regime needs: the reason why no VAT is charged is asked only when you charge none. Change the regime and the form follows.
- The late-payment penalty, the recovery indemnity and the early-payment discount are shown where your country's law asks for them on a business customer's invoice (France, for example).
- A field your regime or country does not use stays visible while it holds a value, so nothing stored is ever hidden.
- Invoices already issued keep the identity they were signed with. A change applies to the next ones.
- Only owners can open this screen.

**See also:** [VAT regime](help:user.money.vat.regime) · [Organisation type](help:user.money.legal.seller-kind) · [E-invoicing](help:user.money.einvoice.overview)

<!-- anchor: user.money.legal.seller-kind -->
### Organisation type

**Audience:** Owner

You run either a business or a non-profit association, and your invoices should read accordingly.

<p><img src="images/user-money-legal-seller-kind--f.en.jpg" width="280"></p>

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity) and scroll to **Invoice mentions**.
2. Choose **Company / business** or **Association (non-profit)**.
3. Tap **Save**.

**Good to know**

- For an association, the example texts change (for instance a registration such as RNA instead of a trade register). Which payment clauses print depends on your country and on the customer's capacity, not on the organisation type.
- An association with no trading activity is normally outside the scope of VAT. The screen warns you if you pick "exempt" for an association; confirm the right choice with your accountant.

**See also:** [Customer capacity](help:user.money.legal.customer-capacity) · [VAT regime](help:user.money.vat.regime)

<!-- anchor: user.money.legal.customer-capacity -->
### Default customer capacity

**Audience:** Owner

Business customers and private individuals are not owed the same payment clauses. You set the default for the workspace.

<p><img src="images/user-money-legal-customer-capacity--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, find **Default customer capacity**.
2. Choose **Not stated**, **Business** or **Consumer**.
3. Tap **Save**.

**Good to know**

- The statutory late-penalty, recovery-indemnity and discount defaults apply only to business customers of a French workspace; for other countries nothing is printed unless you wrote it. A consumer never receives the recovery indemnity.
- A member's own capacity wins over this default.
- Every invoice keeps the clauses it was issued with.

**See also:** [Late-payment penalty](help:user.money.legal.late-penalty) · [Recovery indemnity](help:user.money.legal.recovery)

<!-- anchor: user.money.legal.legal-form -->
### Legal form and capital

**Audience:** Owner

Your invoices state the legal form of your business and, where it applies, its share capital.

<p><img src="images/user-money-legal-legal-form--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Legal form & capital**.
2. Under **Legal form**, pick your business's form from your country's list, for example SARL or GmbH.
3. If the form has a share capital, enter it under **Share capital**. The line below shows the mention as invoices print it, in your invoice language, for example "SARL au capital de 7 500 €" on French invoices.
4. Tap **Save**.

**Good to know**

- If your form is not in the list, pick **Other: keep my own text** and type the line as it should print, up to 300 characters (an association might write "Association loi 1901").
- In a country without a list, you type the line yourself.
- If you typed the line before the list existed and it reads as a form from the list, the screen offers that entry; tap **Use it** to take it, or keep your text.
- Check the exact wording required for your legal form with your accountant.

**See also:** [Trade register](help:user.money.legal.registration)

<!-- anchor: user.money.legal.registration -->
### Trade register

**Audience:** Owner

You show where your organisation is registered.

<p><img src="images/user-money-legal-registration--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Trade register**.
2. Type the registration line, for example "RCS Saint-Brieuc 680 357 910". An association might enter an RNA number, and a SIRET if it has one.
3. Tap **Save**.

**Good to know**

- This line is a mention printed on the document. The identifier the e-invoice itself needs is the [company registration number](help:user.money.legal.legal-id) or the [VAT number](help:user.money.vat.number), depending on your regime.

**See also:** [Legal form and capital](help:user.money.legal.legal-form)

<!-- anchor: user.money.legal.payment-terms -->
### Payment terms

**Audience:** Owner

You state when invoices are due.

<p><img src="images/user-money-legal-payment-terms--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Payment terms**.
2. Type your terms, for example "Payment within 30 days of the invoice date".
3. Tap **Save**.

**Good to know**

- Left empty, invoices print "Payment on receipt."
- A member can have their own payment terms; those print on that member's documents instead.
- Reminders do not read this text: they count from the invoice date plus **Days to pay before the first reminder** in the reminder rules. The payment terms are only what the document prints. The first one is due the day after that.

**See also:** [Reminder rules](help:user.money.reminders.rules)

<!-- anchor: user.money.legal.late-penalty -->
### Late-payment penalty

**Audience:** Owner

You state the penalty for late payment.

<p><img src="images/user-money-legal-late-penalty--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Late-payment penalty**.
2. Type your clause, or leave it empty.
3. Tap **Save**.

**Good to know**

- Left empty, nothing is invented for you, except for a French workspace invoicing a business customer, where the statutory wording prints (three times the legal interest rate).
- Confirm the clause that applies to your country with your accountant.

**See also:** [Default customer capacity](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.recovery -->
### Recovery indemnity

**Audience:** Owner

You state the fixed indemnity for collection costs.

<p><img src="images/user-money-legal-recovery--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Recovery indemnity**.
2. Type your clause, or leave it empty.
3. Tap **Save**.

**Good to know**

- Left empty, the fixed indemnity of €40 prints only on invoices from a French workspace to a business customer.
- A consumer never receives this mention.

**See also:** [Default customer capacity](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.escompte -->
### Early-payment discount

**Audience:** Owner

You say whether paying early earns a discount.

<p><img src="images/user-money-legal-escompte--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Early-payment discount**.
2. Type the conditions of your discount, or leave it empty.
3. Tap **Save**.

**Good to know**

- Left empty, invoices from a French workspace to a business customer print "No discount for early payment."; elsewhere the line is left out unless you write one.

**See also:** [Payment terms](help:user.money.legal.payment-terms)

<!-- anchor: user.money.legal.insurance -->
### Professional insurance

**Audience:** Owner

If your activity requires you to name your professional insurance, it prints on your invoices.

<p><img src="images/user-money-legal-insurance--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Professional insurance**.
2. Type the insurer, the policy and the geographical cover as they should read.
3. Tap **Save**.

**Good to know**

- There is no default: an empty field prints nothing.
- Whether you must state it depends on your activity. Ask your accountant.

**See also:** [Special mentions](help:user.money.legal.special-mentions)

<!-- anchor: user.money.legal.special-mentions -->
### Special mentions

**Audience:** Owner

A line of your own that must appear on every invoice.

<p><img src="images/user-money-legal-special-mentions--f.en.jpg" width="280"></p>

**Steps**

1. In **Invoice mentions**, tap **Special mentions**.
2. Type the text.
3. Tap **Save**.

**Good to know**

- Nothing prints when the field is empty.
- Below the mentions, when the **Envelope address window** feature is on, **Address window** sets where the recipient's address sits so it shows through a window envelope.

**See also:** [The invoice PDF template](help:user.money.reports.invoice-template)

<!-- anchor: user.money.vat.regime -->
### VAT regime

**Audience:** Owner

You declare how your organisation stands with VAT. The choice decides which number your documents need.

<p><img src="images/user-money-vat-regime--f.en.jpg" width="280"></p>

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity).
2. Under **Do you charge VAT?**, choose **Our activity is outside VAT (association, public body)**, **We are below the limit for small businesses** or **We charge VAT**.
3. Tap **Save**.

**Good to know**

- Outside the scope of VAT: no VAT number is printed; the company registration number identifies you.
- Below the limit for small businesses: your VAT number if you have one, otherwise your registration number. If you charge VAT, your VAT number is asked for.
- Choosing the regime is a tax decision, not a software setting. Confirm it with your accountant before you issue invoices.
- In this version the app issues invoices itself for workspaces in the member states of the European Union, the United Kingdom, Switzerland and Canada, to domestic customers, whichever of the three answers you give. In Spain, Italy, Poland and Romania the national invoicing platform must be open for your business first. Elsewhere, keep statements here and issue invoices outside the app.

**See also:** [VAT number](help:user.money.vat.number) · [Company registration number](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.small-business-limit -->
### The limit for small businesses

**Audience:** Owner

A business below the limit for small businesses charges no VAT. DesKilo compares your turnover of the year with the limits of your country and tells you when it comes close to one or passes it.

**Steps**

1. Open [Invoicing](app:/invoices) and unfold **Legal notes**. If you sell at a till, the same notice stands on the page **Day close**.
2. Read your turnover, the part of it from the till, the limit and the day it was passed.
3. If the notice says that the sales of the till now count, tap **I have read this**. It does not come back for that limit and year.
4. When your exemption ends, change your answer under **Do you charge VAT?** in [Legal identity & e-invoicing](app:/legal-identity).

**Good to know**

- Your invoices and the sales of your till count, without VAT, on the days of your business. Credit notes and corrections at the till are taken off. An invoice paid at the till counts once, as an invoice.
- The notice appears for businesses in Germany and in France. A turnover exactly at the limit has not passed it.
- In Germany the first limit ends the exemption with the year, the second one from the day it is passed.
- In France a business that sells goods has two pairs of limits: everything it sells against the limits for goods, and its services alone against the limits for services. A business without goods has the limits for services only.
- Invoices that do not say whether they sold goods or a service count as services. Food eaten on your premises and lodging belong to the goods in France, but the app does not recognise them.
- Invoices and receipts in another currency are named and not counted. The sale of equipment you used yourself counts here, though French law leaves it out: take it off yourself.
- In Germany an invoice counts on the day it is paid, and a part payment counts with its part. A credit note is taken off when you give the money back. What is invoiced and not yet paid stands beside the turnover with its sum and does not count yet.
- If an invoice in Germany or in France is marked as paid but nobody recorded the day, the notice names it and does not count it.
- In France a new rule holds from 1 July 2026, and the app uses it for 2026 and every later year: the day counts on which the VAT would fall due. A service counts on the day it is paid, or on the day of its invoice if you chose that for your VAT. Goods count on the day they are delivered, or on the day of the invoice if it names no delivery day.
- For 2025 and earlier years in France, and in every other country, the app counts an invoice on the day it is issued. An invoice for a service in France that was issued in December 2025 and paid in January 2026 therefore counts in both years.
- Where the rule changes from one year to the next, an amount can count in neither. In France this is the turn from 2025 to 2026: the first year asks for the day of the invoice, the second for the day of delivery or of payment. Goods delivered, or money that came in, in the first year for an invoice of the second are then missing in both. The notice names these invoices with the missing amount without VAT, also in the year after. A credit note for such an invoice is taken off all the same. Ask your accountant in which year the amount belongs.
- The French rule has not been confirmed by a tax professional yet. The notice says so where it names the day that counts.
- In France, in the year you start, the limits are reduced to the days left in the year. The app does not know your first day of business and shows the full limits.
- The app never changes your VAT setting by itself, and it does not decide which sale is the first with VAT. Ask your tax office.

**See also:** [Reason no VAT is charged](help:user.money.vat.exemption-reason) · [VAT regime](help:user.money.vat.regime)

<!-- anchor: user.money.vat.flat-rate -->
### Flat-rate regime in Italy

**Audience:** Owner

An Italian business that charges no VAT says which flat-rate regime it is under. The answer decides the note on its invoices and the code of the regime in its electronic invoices.

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity).
2. Under **Do you charge VAT?**, choose one of the two answers without VAT.
3. Under **Which flat-rate regime are you under?**, keep **The ordinary one, or none**, or choose **The one for associations (art. 86 of Legislative Decree 117/2017)**.
4. Tap **Save**.

**Good to know**

- The question appears only for a business in Italy that charges no VAT. If you leave it alone, the ordinary regime counts.
- Art. 86 is for registered voluntary organisations and associations of social promotion that have chosen it. The app does not check it: decide it with your adviser.
- Under art. 86 the invoice prints the reference to that article. An electronic invoice written on or after 11 January 2027 states the code RF21; one written before that day states RF19, as the format of that time knows no other.
- An invoice keeps the regime it was issued with, and its credit note says the same, whatever you choose later.

**See also:** [Reason no VAT is charged](help:user.money.vat.exemption-reason) · [VAT regime](help:user.money.vat.regime)

<!-- anchor: user.money.vat.reverse-charge -->
### Reverse charge for EU businesses

**Audience:** Owner

When you charge VAT and invoice a business in another EU country, the tax can be due by the customer.

<p><img src="images/user-money-vat-reverse-charge--f.en.jpg" width="280"></p>

**Steps**

1. Choose **VAT-registered (charges VAT)** as the regime.
2. Switch **Reverse charge for EU businesses** on or off.
3. Tap **Save**.

**Good to know**

- On: a general service (not connected with the premises) to a business in another EU country is reverse-charged. A desk, an office or a room never is: it carries your VAT, whatever the customer's VAT number. The app issues such an invoice once the customer's VAT number was found valid in [VIES](#vat-number-check-vies); otherwise, or with that feature off, you issue it outside the app with your accountant.
- Off: turn it off if you never invoice businesses abroad.
- The option appears only for the VAT-registered regime.

**See also:** [VAT treatment of a member](help:user.members.vat-treatment)

<!-- anchor: user.money.vat.vies -->
### VAT number check (VIES)

**Audience:** Owner · Billing administrator

Before a general service is reverse-charged to a business in another EU country, the app needs evidence that the customer is a business: its VAT number found valid in VIES, the EU's register of VAT numbers.

**Steps**

1. Open the member page and tap **VAT number check (VIES)**.
2. Tap **Check now**.
3. The row then reads **Valid** with the consultation number and the date, **Not valid in VIES**, or **VIES did not answer**.

**Good to know**

- The consultation number is kept on the member and frozen on every reverse-charged invoice as evidence.
- Issuing refuses a reverse charge without a valid check of this very number made in the last 90 days, and says so: **A valid VIES check of the member's VAT number**. When VIES does not answer, try again later; the invoice never falls back to your VAT on its own.
- A desk, an office or a room is never reverse-charged, so it needs no check.
- The row appears for whoever may issue invoices, when the **VAT number check (VIES)** feature is on.

**See also:** [Reverse charge for EU businesses](#reverse-charge-for-eu-businesses) · [Place of supply of a service](#place-of-supply-of-a-service)

<!-- anchor: user.money.vat.recap -->
### EU sales list

**Audience:** Owner

Each month in which you reverse-charge services to businesses in other EU countries, or sell them goods without VAT, your tax office expects a list of them: the Zusammenfassende Meldung in Germany, modelo 349 in Spain; in France the DES for services and a list of its own for goods.

**Steps**

1. Open [VAT declarations](https://fdittgen-png.github.io/deskilo/#/vat-declarations) and pick the period.
2. Tap **EU sales list (CSV)**.
3. File it on your tax office's portal, or hand it to your accountant.

**Good to know**

- The list sums, per month and per customer VAT number, what your issued invoices reverse-charged, and on a line of its own the goods sold without VAT to other EU countries; a desk at your own VAT never appears.
- While one is due, **Invoicing** shows a notice: **An EU sales list is due for** the month.
- The file has fixed columns: period, country, VAT number, customer, amount, documents, goods or services.
- It needs the **EU sales list** feature.

**See also:** [VAT number check (VIES)](#vat-number-check-vies) · [Reverse charge for EU businesses](#reverse-charge-for-eu-businesses)

<!-- anchor: user.money.vat.due -->
### When VAT falls due

**Audience:** Owner

Each invoice's VAT falls due on the day the law of your country sets — when you are paid, when the service is performed, or when you invoice. You keep that rule, or choose the option your country allows.

<p><img src="images/user-money-vat-due--f.en.jpg" width="280"></p>

**Steps**

1. Choose **VAT-registered (charges VAT)** as the regime.
2. In **VAT falls due**, keep the first option, your country's legal rule, or choose the option your country allows: **On invoices (accrual)** in France, **On receipts (cash)** elsewhere.
3. Tap **Save**.

**Good to know**

- The legal rule for services: on receipts in France; the month the service is performed in Germany and Spain, advance payments when received; the invoice or the payment, whichever comes first, in Italy, the United Kingdom and Canada; the invoice in Switzerland.
- On receipts, an invoice paid in instalments falls into as many periods as it had payments. A credit note counts when it is issued (on receipts, when refunded), never in the period of the invoice it corrects.
- The choice is printed on every invoice and drives the [VAT declaration](help:user.money.vat.declaration), the VAT report and the FEC and DATEV exports alike. A French space that never chose follows payments for services and deliveries for goods, and its owner is told once.
- Which option applies to you is a tax question for your accountant.
- An invoice keeps the rule it printed: one issued on receipts waits for the money, one that printed the option for the debits is due when issued, whatever the space chooses later.
- In Italy, if you settle VAT when you are paid, the electronic invoice says so too: the regime RF17, and VAT that falls due later. It reads the rule the invoice was issued with, as the printed sentence does.

**See also:** [Preparing the VAT return](help:user.money.vat.declaration) · [Goods and services in France](help:user.money.vat.due-goods)

<!-- anchor: user.money.vat.due-goods -->
### Goods and services in France

**Audience:** Owner

You sell goods and services in France and want to know in which month the VAT of each falls due. They follow two different days, also when one invoice holds both:

- Goods: with their delivery, even while the invoice is unpaid.
- Delivery charges: with the goods they go with, unless the charge is **A service of its own**: see [Delivery charges](help:user.money.delivery-charges).
- Services: when they are paid. A payment of part of the invoice counts for the services by their share of it.
- A deposit: when it is paid, also for goods.

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity). In **VAT falls due**, keep **Services when paid, goods on delivery**. If you opted for the debits, choose **On invoices (accrual)**: goods and services then have one day, that of the invoice.
2. Invoice goods and services as you like, apart or together.
3. Open [VAT declaration](app:/vat-declarations) and prepare the month: it holds the goods delivered in it and the money received for services.

For example, an invoice of December holds €600.00 of goods and €600.00 of services, VAT of 20 % included, and half of it is paid in January. The VAT due is €100.00 in December, for the goods, and €50.00 in January, for half of the services. The last €50.00 follow with the rest of the money.

**Good to know**

- The invoice says it in French. With services only: "TVA acquittée sur les encaissements." With goods and services: "TVA sur les prestations de services acquittée sur les encaissements." With goods only, it says nothing about the day.
- An invoice issued before this rule keeps the one it printed. A credit note follows the invoice it credits.
- The rule follows the official French texts (CGI, art. 269, 2). No professional has confirmed it yet: have your accountant confirm it for your business.

**See also:** [When VAT falls due](help:user.money.vat.due) · [Preparing the VAT return](help:user.money.vat.declaration)

<!-- anchor: user.money.vat.account -->
### VAT account

**Audience:** Owner

Your accountant wants collected VAT booked on a specific account.

<p><img src="images/user-money-vat-account--f.en.jpg" width="280"></p>

**Steps**

1. Choose **VAT-registered (charges VAT)** as the regime.
2. Type your account number in **VAT account**.
3. Tap **Save**.

**Good to know**

- The accounting export books collected VAT on this account. Left empty, it uses 445710.

**See also:** [Accounting exports](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.number -->
### VAT number

**Audience:** Owner

Your VAT identification number appears on your invoices and e-invoices.

<p><img src="images/user-money-vat-number--f.en.jpg" width="280"></p>

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity).
2. Type the number in **VAT number**.
3. Tap **Save**.

**Good to know**

- The field stands beside the company registration number, whatever you answer about VAT. Outside VAT, the registration number identifies you.
- Your members have their own VAT number in their settings, for their documents.

**See also:** [Company registration number](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.exemption-reason -->
### Reason no VAT is charged

**Audience:** Owner

When no VAT is charged, the law usually wants the reason printed on the invoice.

<p><img src="images/user-money-vat-exemption-reason--f.en.jpg" width="280"></p>

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity).
2. Under **Do you charge VAT?**, read the sentence your invoices print. The app takes it from your answer and your country.
3. For another reason, tap **Use another text** and type it in **Why no VAT is charged**.
4. Tap **Save**.

**Good to know**

- The app proposes the usual sentence. Your accountant confirms that it is the one that applies to you.
- The sentence is printed on every invoice without VAT, also on those of a small business. The app issues these invoices itself.
- In Italy the sentences of the flat rate and of VAT settled when you are paid name the new law from 1 January 2027. A document issued until 31 December 2026 keeps its sentence, also on a copy and on a credit note made later.

**See also:** [VAT regime](help:user.money.vat.regime)

<!-- anchor: user.money.legal.legal-id -->
### Company registration number

**Audience:** Owner

If you are outside the scope of VAT, your registration number identifies you on e-invoices.

<p><img src="images/user-money-legal-legal-id--f.en.jpg" width="280"></p>

**Steps**

1. Under **Do you charge VAT?**, choose **Our activity is outside VAT (association, public body)**.
2. Type the number in **Company registration number**.
3. Tap **Save**.

**Good to know**

- The field stands beside the VAT number, whatever you answer about VAT.
- An association usually uses its registration (for instance RNA, or SIRET if assigned).

**See also:** [Trade register](help:user.money.legal.registration)

<!-- anchor: user.money.legal.address -->
### Structured address

**Audience:** Owner

An e-invoice needs your address in separate parts, not as one block of text.

<p><img src="images/user-money-legal-address--f.en.jpg" width="280"></p>

**Steps**

1. Open [Legal identity & e-invoicing](app:/legal-identity).
2. Fill **Street**, **Post code** and **City**.
3. Tap **Save**.

**Good to know**

- The street starts from the address already in your workspace settings, so you complete it rather than retype it.
- Invoices cannot be issued without the workspace postal address.

**See also:** [Letterhead address](help:user.workspace.settings.address)

<!-- anchor: user.money.vat.rates -->
### Setting the rates

**Audience:** Owner · Billing administrator

You list the VAT rates your invoices may use. What members pay does not change: prices include VAT, and the tax is extracted from them.

<p><img src="images/user-money-vat-rates--f.en.jpg" width="320"></p>

**Steps**

1. Open [VAT](app:/vat) (from **Legal identity & e-invoicing**, tap **VAT rates**).
2. On an empty list, tap **Use the usual rates** (if your country has a catalogue) to start from your country's rates, or **Add a rate** and fill the name and **Rate %** (0 to 99.99).
3. Tap the star on exactly one rate to make it the default.
4. Tap **Save**.

**Good to know**

- The usual rates are a starting point. Which supply falls under which rate is a question for your accountant.
- The default rate is used by subscriptions and by anything without its own rate.
- A rate still used by an invoice or a service is kept, deactivated, rather than deleted.
- With no default rate in force while you are VAT-registered, no invoice can be issued; the legal identity screen warns about it.
- This screen needs the **VAT management** feature; the VAT rates entry on the legal identity screen shows only for the VAT-registered regime.

**See also:** [VAT groups](help:user.money.vat.groups) · [Change by law](help:user.money.vat.change-by-law)

<!-- anchor: user.money.vat.groups -->
### VAT groups

**Audience:** Owner · Billing administrator

A group says what kind of rate this is, so the invoice puts it in the right category.

<p><img src="images/user-money-vat-groups.en.jpg" width="320"></p>

**Steps**

1. Open [VAT](app:/vat).
2. On each rate, when the **VAT groups** feature is on, choose a **Group**: **Standard**, **Intermediate**, **Reduced**, **Super-reduced**, **Zero rate**, **Exempt**, **Not subject**, **Deposit (outside VAT)** or **Excise-bearing**.
3. For an exempt or not-subject group, pick the **Exemption reason** that appears: the article of the EU VAT Directive that exempts it, or **Not subject to VAT**. The invoice prints its legal wording in the language of your documents; a reason written before the list stays shown until you pick one.
4. Tap **Save**.

**Good to know**

- **What falls in each group** lists examples for your country, as a guide only.
- A line outside VAT, such as a refundable deposit, cannot share a document with taxed lines; issue it on its own.

**See also:** [Setting the rates](help:user.money.vat.rates)

<!-- anchor: user.money.vat.ch-return -->
### The Swiss return: Ziffern 205 and 383

**Audience:** Owner · Billing administrator

Your space is in Switzerland, and you want the supplies you opted to tax and the acquisition tax in the right boxes.

**Steps**

1. In [Legal identity & e-invoicing](app:/legal-identity), under **Letting and the option (Switzerland)**, turn on **We only let bare rooms** if you let rooms without services. Then turn on **We opted for taxation (art. 22 MWSTG)** if you opted, and enter the **Option effective from (YYYY-MM-DD)**.
2. Record an expense bought from a supplier abroad with **Bought from a supplier abroad** turned on.
3. Open [VAT declaration](app:/vat-declarations) and prepare the period.
4. Download **MWST return, eCH-0217 XML (ePortal upload)** and upload it on the ePortal.

**Good to know**

- Ziffer 205 is the part of your sales (Ziffer 200) that is a bare letting taxed because you opted. The invoice's property lines give that part. The return still counts it in 200.
- Ziffer 383 is the acquisition tax. It is declared as tax owed, and its deductible share counts with the input tax. It is not part of the turnover.
- In the eCH-0217 file, the opted supplies are written as `opted`, and the acquisition tax as one `acquisitionTax` element per rate.
- An operator who edits the boxes in **Tax reference data** names the extra lines a box adds in **Other line categories it adds (comma separated, e.g. acquisition)**. Ziffer 383 carries `acquisition`.

**See also:** [Preparing the VAT return](help:user.money.vat.declaration) · [The VAT of an expense](help:user.money.expenses.vat)

<!-- anchor: user.money.vat.change-by-law -->
### Change a rate by law

**Audience:** Owner · Billing administrator

A rate changes from a given date. Old supplies keep the old value; the new one applies from that day.

<p><img src="images/user-money-vat-change-by-law.en.jpg" width="320"></p>

**Steps**

1. Open [VAT](app:/vat) and make sure the rate is saved.
2. Tap the **Change by law** button on the rate.
3. Type **New rate %** and the **Effective date**, typed as you write dates or picked from the calendar. A day that is not after the current rate's start is said under the field; nothing you typed is lost.
4. Tap **Save** in the panel (a sheet on a phone), then **Save** on the screen.

**Good to know**

- The old rate closes on that date and a new one opens, with the star moved along if it was the default.
- Nothing already issued is re-pointed.
- After a change of the rate, a part a customer paid in advance keeps the rate it was paid with in France and the United Kingdom; in Germany the new rate applies to the whole sale: see [A deposit on a quote](help:user.money.quotes.deposit).

**See also:** [Setting the rates](help:user.money.vat.rates)

<!-- anchor: user.money.vat.declaration -->
### Preparing the VAT return

**Audience:** Owner

You want the VAT of a period computed from your invoices and payments, ready to file with the tax office or hand to your accountant. Whoever reads the finances may open the page, read the returns and export their files; only the owner prepares and files a return.

What you sell at the till is in the figures of the return, each sale and correction on its own day and at the rate its receipt has. Money given back changes nothing in the tax: the correction before it does. An invoice paid at the till counts once, as the invoice it is. A day nobody closed counts too, and the page names it with its till and its amount, because your books do not hold it yet. A box that holds sales at the till says so; when its invoices come to another amount today than when you declared, both amounts stand under it.

A return you declared before the till was in it does not change. The page says how many of its sales and corrections are not in it and their total. If you have not declared them another way, an owner taps **Take them into the next return**: the next return then holds them as a correction. A sale that reaches the server after the return was declared goes into the next return by itself.

<p><img src="images/user-money-vat-declaration.en.jpg" width="280"></p>

**Steps**

1. Open [VAT declaration](app:/vat-declarations).
2. Choose the **Period** and tap **Prepare**.
3. Open the result with **PDF** or **XML export**, or look at **VAT report (PDF)** and **VAT report (CSV)**.
4. File the return yourself with the tax authority (or through your accountant), then tap **Mark as filed** and type the **Receipt reference from the tax authority**.

**Good to know**

- **Bills can be missing from a return.** The return names each one, and filing asks you first: see [Bills missing from the VAT return](help:user.money.vat.left-out).
- It exists only under the VAT-registered regime. The note at the top says when the period's VAT falls due.
- **The VAT report holds the till as the return does**: one line for each closed day of a till, for each day nobody closed and for each correction, with its rate and the number it has in your books. Days not closed, and what neither the list nor the return holds, are named with their amount.
- **In Spain and Italy the files beside the return hold the till.** Spain's book of issued invoices and the SII message have one entry for each run of receipts of a day, one for a single receipt and one for each correction. The Modelo 347 names customers, so it holds no sale at the till. Italy gets a file of its own, **Takings of the till by day (CSV)**; its register of issued invoices stays without them. What a file leaves out is named with its amount before you save it. If the till cannot be read, no file is saved: try again.
- The server computes the figures, from the invoices, the payments recorded one by one and each invoice's tax point. Each rate is split by category: standard, reverse charge, exempt and zero-rated stay apart. Settlements are left out; their payment counts for the invoices they regroup.
- **Sales without VAT** stand apart by their kind in the returns of Germany, France, Switzerland and Spain: goods sold abroad, services for customers abroad, work on buildings abroad, sales for which the customer owes the VAT, and exempt sales. The returns of the United Kingdom and Italy count work on buildings abroad in their total of sales. A return you have already filed keeps its boxes. If a return is prepared but not filed, prepare it again.
- In every other country, **work on buildings abroad** stands on a line of its own, with its amount before VAT. It is taxed where the building stands and is in no box of the return. Enter the amount where your tax office asks for it; when in doubt, ask your tax adviser.
- A return goes **Draft** → **Prepared** → **Filed**. Preparing again replaces the figures; once filed, nothing changes it. If an invoice or a payment of the period changed since you prepared it, the app refuses to mark it filed until you prepare it again. Where you keep accounting periods, filing closes the period of the return, so you can mark it as filed from the day after its last day.
- The **Period** list offers only periods of the length chosen under **VAT return period** in [Legal identity & e-invoicing](app:/legal-identity) — monthly, quarterly or annual; quarterly until you choose. A period that overlaps a filed return cannot be prepared.
- **PDF** and **XML export** list the boxes of your country's form — the French CA3, the German UStVA, the UK VAT return, the Swiss MWST return, the Canadian GST/HST return, the Spanish Modelo 303, the Italian periodic settlement — with each amount rounded the way that form wants it: whole euros on the CA3, whole euros with the cents dropped on the UStVA bases, whole pounds on UK boxes 6 to 9. Sales are split by category (exports, intra-EU services, exempt), deductible VAT on fixed assets apart from the rest. Any other country gets one box per rate.
- In Germany and France, **ELSTER file (UStVA)** and **EDI-TVA file (CA3)** write the prepared return in the format the filing channel takes, from the same boxes as the PDF. Hand the ELSTER file to your transmission software or tax adviser, the EDI-TVA file to your EDI partner; the app transmits nothing. The ELSTER file asks for the Steuernummer each time (it is not the VAT number) and covers a month or a quarter; the EDI-TVA file takes the SIREN from the registration number or from a French VAT number.
- A filed period is locked. If something in it changes afterwards — an invoice voided, a payment recorded late with an earlier date — the filed return stays as it was, and the next return you prepare carries the difference as a **Correction of** that period, on its own line. Filing that return records the correction, so it is declared once. On the French form the corrections go to lines 15 (VAT to pay back) and 21 (other VAT to deduct); elsewhere they add to the rate's boxes of the current period.
- With **Input VAT** on, the return also lists the **Deductible VAT** of the expenses approved in the period, per rate, apart from the sales, and the totals show the **VAT payable** or the **VAT credit**. On the forms it goes to CA3 line 20, UStVA Kz 66, the UK's box 4, the Swiss 400 and the Canadian line 108.
- The app does not transmit a return: France files through EDI-TVA or the professional space on impots.gouv, Germany through ELSTER. The e-invoicing platform carries invoices only.
- It is a filing aid, not tax advice. Verify it against your accounting before filing.

**See also:** [When VAT falls due](help:user.money.vat.due) · [Accounting exports](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.left-out -->
### Bills missing from the VAT return

**Audience:** Administrator · Owner

You want every approved supplier bill to count in the VAT return. DesKilo leaves a bill out while its VAT is not certain, names it, and lets you state what is missing.

**Steps**

1. Open [VAT declaration](app:/vat-declarations) and tap **Open the return**. Above the boxes stands, for example: "1 bill is not in this return: VAT €444.00". Below it is each bill with its supplier, its number and the reason.
2. Tap **State the VAT to deduct** beside the bill.
3. Check the VAT rate, the VAT and the **Deductible share (%)** of each line, and switch on **Service bought** where the line is one. If the bill has no date, enter the **Date on the document**.
4. Tap **Save**. The bill leaves the list.
5. If the return was already prepared, tap **Prepare** again, so that its figures include the bill.

**Good to know**

- **Why a bill is left out.** It has VAT, but one of these is missing or wrong: "No VAT rate is stated.", "The deductible share is not stated." or "The VAT does not match its rate." These you repair here. If the exchange rate is missing, or deducting VAT is switched off for the business, stating the VAT does not help, and no button is offered.
- **A bill without a date is counted**, on the day it was approved. It is named by itself, so that you can enter the date on the paper.
- **Where else you find it.** **State the VAT to deduct** also stands on the bill's page and in **Purchases**. In the table on a large screen the bill has a mark beside its supplier, and the button is in its row. The list of missing bills also appears under [Does the period add up?](help:user.money.accounting.period-check) once you have checked the period.
- **Who may do it.** Whoever has the right **Approve expenses**. Everybody else reads what is missing and who can state it. If you submitted the bill yourself, another person who may approve states its VAT; the app names who can.
- **What is paid and owed stays as it is.** Only the VAT is stated. The amount of the bill does not change.
- **Before filing, the app asks.** While a bill is missing, or the list could not be read, **Mark as filed**, the filing file and **Submit through MTD** ask first. **Cancel** files nothing. **File all the same** goes on without the missing bills.
- **A bill of a period already filed** stays on the list of later returns until its VAT is stated. The next return you prepare then carries it as a correction.
- A business that charges no VAT deducts none: its bills ask for nothing.
- **Payments on orders without a document** stand in a list of their own, on the page of the return and in the check of a period: confirmed money on a sales order that has neither its invoice nor a deposit invoice, with the order, the customer, the day and the amount. The list does not change the figures of the return. A business without VAT has none. Each payment says why it is there:
  - The app makes no deposit invoice in your country (it does so in France, the United Kingdom, Germany, Austria and Spain today): ask a tax adviser how the VAT on it is stated.
  - Standalone invoices are switched off: switch on **Standalone invoices**, and the deposit invoice can be made.
  - Something is missing for the invoice: the list names it. Complete it on the page of the order, then choose **Make the deposit invoice**.
  - No deposit invoice has been made for it, for example because the money came in before the app made them: choose **Make the deposit invoice**. The payment leaves the list, and the check and the return are read again.
  - A part of it went to another invoice: no deposit invoice can be made for the rest. Invoice the order, and the payment leaves the list.
- **Money of an earlier period** stays in that list until it has a document, and says so: it may already stand in an earlier return. Look there before you make the deposit invoice. The button needs the right to issue invoices; whoever may only read the finances sees the payments and **Open the order**. Before a return is filed, the app asks about these payments too.

**See also:** [Preparing the VAT return](help:user.money.vat.declaration) · [Fill in a supplier bill](help:user.money.purchases.bill-form)

<!-- anchor: user.money.einvoice.overview -->
### The e-invoicing platform

**Audience:** Owner · Billing administrator

You tell DesKilo where to post your invoices as machine-readable files.

<p><img src="images/user-money-einvoice-overview--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config) (also reachable from **Legal identity & e-invoicing**).
2. Fill **Upload URL** and **Token or credential**, and the two optional fields if your platform asks for them.
3. Tap **Save**. **Remove the platform** clears the settings.

**Good to know**

- Any platform that accepts an upload with a token works: an approved platform, a Peppol access point, a national platform.
- The token is stored on the server and never shown again.
- The valid file is an EN 16931 invoice. Whether your country requires a platform, and which, is something to confirm with your accountant.
- Posting the file is the second of three steps: see [What the app issues, and what stays with your accountant](help:user.invoicing.scope).
- In Italy, Spain, Poland and Romania no live invoice is issued before the installation's operator has recorded the production authorisation of the national platform (in Italy the SdI): its reference and its day, under **National e-invoicing channels**, which the operator finds behind the three dots of [My places](app:/me/spaces). Check the connection first: **Send a test document** in the setup guide's e-invoicing step: the proforma of a member's current month, with a test number, goes to the platform's test environment with its test credentials. Nothing is issued, numbered or booked. Once the platform accepts it, the setup step says the test is accepted; it does not open live issuing. New credentials or another seller identity ask for a new test and a new record. A workspace that already issued on a test keeps issuing until the operator records its authorisation.

**See also:** [Sending an e-invoice](help:user.money.einvoice.send) · [Receive your suppliers' e-invoices](help:user.money.einvoice.receive) · [Legal identity](help:user.money.legal.identity)

<!-- anchor: user.money.einvoice.endpoint -->
### Upload URL

**Audience:** Owner · Billing administrator

The address at which your platform receives invoices.

<p><img src="images/user-money-einvoice-endpoint--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. Paste the address in **Upload URL**, exactly as your platform documents it.
3. Tap **Save**.

**Good to know**

- It comes from your platform's documentation or your provider.

**See also:** [Token or credential](help:user.money.einvoice.token)

<!-- anchor: user.money.einvoice.token -->
### Token or credential

**Audience:** Owner · Billing administrator

The secret that proves to the platform that the upload is yours.

<p><img src="images/user-money-einvoice-token--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. Paste the key in **Token or credential**.
3. Tap **Save**.

**Good to know**

- Once saved, the screen says "A token is stored". Type a new one only to replace it.
- It is kept on the server and never comes back out.

**See also:** [Auth header](help:user.money.einvoice.auth-header)

<!-- anchor: user.money.einvoice.auth-header -->
### Auth header

**Audience:** Owner · Billing administrator

The name of the header that carries the token.

<p><img src="images/user-money-einvoice-auth-header--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. If your platform expects another header than the standard one, type its name in **Auth header (default Authorization)**.
3. Tap **Save**.

**Good to know**

- Left empty, **Authorization** is used.

**See also:** [File field name](help:user.money.einvoice.file-field)

<!-- anchor: user.money.einvoice.file-field -->
### File field name

**Audience:** Owner · Billing administrator

The name of the form field that carries the invoice file.

<p><img src="images/user-money-einvoice-file-field--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. If your platform expects another field name, type it in **File field name (default file)**.
3. Tap **Save**.

**Good to know**

- Left empty, **file** is used.

**See also:** [Upload URL](help:user.money.einvoice.endpoint)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Customer delivery service

**Audience:** Owner · Billing administrator

Your customer may receive its invoices elsewhere than a government platform: its own Peppol access point, portal or agreed upload service.

<p><img src="images/user-money-einvoice-customer-delivery--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. In **Customer delivery service**, fill the same four fields as above.
3. Tap **Save**.

**Good to know**

- It is separate from the government platform. Both can be set up, and each invoice offers both sends.

**See also:** [Sending an e-invoice](help:user.money.einvoice.send)

<!-- anchor: user.money.einvoice.uat -->
### UAT endpoint and token

**Audience:** Owner · Billing administrator

You want to rehearse before sending real invoices.

<p><img src="images/user-money-einvoice-uat--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. Under **Test environments (UAT / Dev)**, fill **UAT upload URL** and **UAT token or credential**.
3. Tap **Save**.

**Good to know**

- The choice of environment appears at send time only while developer mode is on.
- A test send is logged as a test send.

**See also:** [Dev endpoint and token](help:user.money.einvoice.dev)

<!-- anchor: user.money.einvoice.dev -->
### Dev endpoint and token

**Audience:** Owner · Billing administrator

A second test endpoint, for development.

<p><img src="images/user-money-einvoice-dev--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config).
2. Under **Test environments (UAT / Dev)**, fill **Dev upload URL** and **Dev token or credential**.
3. Tap **Save**.

**Good to know**

- Same rules as for UAT. The real submission always goes to the production endpoint.

**See also:** [UAT endpoint and token](help:user.money.einvoice.uat)

<!-- anchor: user.money.einvoice.send -->
### Sending an e-invoice

**Audience:** Owner · Billing administrator

You want to hand an issued invoice over in its machine-readable form.

**Steps**

1. Open an invoice in [Invoicing](app:/invoices) and tap **E-invoice (XML)**.
2. Read the check at the top of the sheet: it says whether the file is ready or what is missing.
3. Tap **Send to the government platform**, **Send to the customer's service**, or download or share the file (**Download Factur-X (PDF)** carries the XML inside the PDF).

**Good to know**

- If something is missing, the sheet lists it. **Complete the legal identity** takes you to the screen that fixes it.
- An invoice signed before you completed your identity keeps what it was issued with. Mark it erroneous and issue a replacement if it matters.
- Which channel a customer must use depends on your country and the customer. Confirm with your accountant.
- If the platform's answer is lost after the document may have left, the invoice shows **outcome unknown** and **Send** is not offered again. Check the platform's own record, then tap **Record what happened** and say what you found, why you are sure and what you checked. Someone who may issue invoices can do this once; nothing is sent by it.
- An invoice that has left is not written anew: sending it again answers with the file that left, even if the rules have changed since. If the platform refused it, correct what was wrong and send it again: a new file leaves, and the refused one is kept.

**See also:** [The e-invoicing platform](help:user.money.einvoice.overview) · [The Invoicing screen](help:user.invoicing.hub)

<!-- anchor: user.money.einvoice.receive -->
### Receive your suppliers' e-invoices

**Audience:** Owner · Administrator with the permission

You connect your French platform once. From then on your suppliers' electronic invoices arrive in DesKilo by themselves.

<p><img src="images/user-money-einvoice-receive--f.en.jpg" width="280"></p>

**Steps**

1. Open [E-invoicing platform](app:/einvoice-config) and choose **French accredited platform (PA)** under **Channel**.
2. Under **French platform**, choose SUPER PDP and enter the **Client id** and the **Client secret** from your account there. **Open an account at SUPER PDP** takes you to its page. With **Another platform with the standard interface**, enter its addresses as well.
3. Tap **Save**, then **Check the connection**. It says which company the account belongs to, and whether it is a live account or a test account.
4. Look at **Receive suppliers’ invoices**. The first good check of your own live account turns it on. With a test account, turn it on yourself.

**Good to know**

- While it is on, DesKilo asks the platform for new invoices every hour. Below the switch you read when it last asked, and what went wrong if something did.
- If you turn the switch off, it stays off: a later check does not turn it on again. On the test side of a business it is off until you turn it on there.
- If the check says that the company number is not yours, use the account of your own business, or correct the number in your legal identity.
- Receiving works once the server of your business has this function; until then the check says that the connection cannot be checked yet. **E-invoice delivery to customers** must be switched on, and only someone with the permission **Manage integrations** can connect the platform.

**See also:** [Received e-invoices](help:user.money.einvoice.received) · [The e-invoicing platform](help:user.money.einvoice.overview)

<!-- anchor: user.money.einvoice.received -->
### Received e-invoices

**Audience:** Owner · Billing administrator

You find the electronic invoices of your suppliers in one place and decide about each of them.

<p><img src="images/user-money-einvoice-received--f.en.jpg" width="280"></p>

**Steps**

1. Open **Received e-invoices** from [Accounting & VAT](app:/money/accounting), or tap the line about supplier e-invoices in **What needs you**. If you also look after the connections, the page is called **E-invoicing platform** and the invoices stand below the settings.
2. Look under **Supplier invoices**. What your platform handed over is read while the page opens and stands there as **To decide**. Nothing is approved or paid by that.
3. To add an invoice you received yourself, tap **Add a supplier invoice (XML or PDF)**, or drop the file on the page. DesKilo reads an XML file at once; in a PDF it looks for the invoice data that comes with it. It then says whether the invoice is in your inbox, was there already, or was set aside.
4. Tap **Match to an expense** if the expense was filed already, or **Reject** and give a reason.
5. Look under **Arrived, not in your inbox** too: what stands there is not among your invoices yet, and says why. Tap **Save the file** to look at it, and **File it all the same** if it is yours after all.

**Good to know**

- An invoice addressed to another company is set aside, and so is one that is already here: the same invoice once more, or one whose number you recorded yourself with a bill of this supplier. It waits there until a person decides.
- **Same number, but not the same.** Two invoices can have the same number, day and total and still differ, for example in the due date, the lines or the bank details. The later one then says **Same number as the invoice of …, but …** and names what differs. Nothing was put aside: both stand here, and a person decides which one holds.
- A file that cannot be read stays there with its reason: a PDF without invoice data, a damaged file, totals that do not add up. Save the file and enter the invoice by hand.
- A PDF may be 10 MB at the most. If you add the same PDF again, it is not stored twice.
- A supplier who is a linked business learns that you rejected its invoice only if you have switched that on: see [Refuse an invoice and tell the supplier](help:user.money.purchases.refusal). Any other supplier does not learn it from DesKilo. Refuse the invoice on your platform too.
- Whoever sees the finances can read this page without looking after the connections. Filing, matching and rejecting also needs the permission **Approve expenses**: what arrived waits until someone who has both opens the page.

**See also:** [Receive your suppliers' e-invoices](help:user.money.einvoice.receive) · [The e-invoicing platform](help:user.money.einvoice.overview)

<!-- anchor: user.money.reports.invoice-template -->
### The invoice PDF template

**Audience:** Owner · Billing administrator

You want your invoices to look like yours: logo, layout, wording.

<p><img src="images/user-money-reports-invoice-template.en.jpg" width="280"></p>

**Steps**

1. Open [Reports](app:/reports?section=templates) and the **Templates** tab.
2. Tap **Report editor**.

**Good to know**

- The template changes the PDF only. The e-invoice XML is never touched.
- An issued invoice keeps the original it was issued with: a template changed later changes only the invoices issued after it. Pictures that make an invoice larger than an original may be keep its original from being kept; use smaller pictures.
- Anyone with permission to design documents can do this.
- A template that does not render never blocks a document: the built-in layout takes over. It prints the lines required by law under the totals, such as when the VAT falls due, the payment terms and the late penalties; so do regrouped invoices printed behind an invoice.

**See also:** [The report editor](help:user.money.reports.editor)

<!-- anchor: user.money.reports.editor -->
### The report editor

**Audience:** Owner · Billing administrator

You design a document on a page, instead of writing code.

<p><img src="images/user-money-reports-editor.en.jpg" width="280"></p>

**Steps**

1. Open [Report editor](app:/report-editor).
2. Pick the document with the chips (Invoice, Proforma, Statement, reminders and the other reports).
3. In **Design**, tap a line to edit it, add lines, or drag to reorder. Tap **Preview** to see it with your data.
4. Tap **Save**.

**Good to know**

- The **Markup** mode edits the same bands as text.
- **Insert image** places a logo, stamp or signature from the image library.
- **Quick preview** renders instantly with your newest invoice, or sample data if there is none. **Reset to default** brings back the built-in layout.
- **Export this design** and **Import a design** carry a design in and out as a file. **Positioned layout (XML)** is for documents that must match a window envelope or a national form.
- Leaving with unsaved work asks first.

**See also:** [Templates and presets](help:user.money.reports.presets) · [Languages](help:user.money.reports.languages)

<!-- anchor: user.money.reports.presets -->
### Ready-made templates

**Audience:** Owner · Billing administrator

You start from a finished design and change what you want.

<p><img src="images/user-money-reports-presets.en.jpg" width="280"></p>

**Steps**

1. Open [Report editor](app:/report-editor) and pick a document.
2. Tap **Templates** and choose **Professional**, **Classic**, **Simple**, **Detailed** or **Formal letter**.
3. Confirm the replacement if the app asks, then edit and **Save**.

**Good to know**

- Replacing a layout can be undone with **Undo**.
- The structural reports (chart of accounts, badges, QR cards) have one shipped layout.
- Invoice templates already carry your legal mentions. They still print only what you entered under [Invoice mentions](help:user.money.legal.identity).

**See also:** [The report editor](help:user.money.reports.editor)

<!-- anchor: user.money.reports.languages -->
### One design per language

**Audience:** Owner · Billing administrator

Your members read their documents in their own language.

<p><img src="images/user-money-reports-languages--f.en.jpg" width="280"></p>

**Steps**

1. Open [Report editor](app:/report-editor).
2. Under the document, choose **Default (all languages)** or one of **EN**, **FR**, **DE**, **ES**, **IT**.
3. Edit the bands for that language and **Save**. **Use the default for this language** removes an own design.

**Good to know**

- A dot on a language means it has its own design; otherwise it inherits the default.
- A member's document prints in their language when a design exists for it, otherwise in the workspace default.

**See also:** [Workspace language](help:user.workspace.settings.language)

<!-- anchor: user.invoicing.hub -->
### The Invoicing screen

**Audience:** Owner · Billing administrator

You open Invoicing and see what you are owed, what to do next and every customer's invoices.

<p><img src="images/user-invoicing-hub--tasks.en.jpg" width="280"></p>

*To do*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-hub.en.jpg" width="280"></p>

</details>

**Steps**

1. Open [Invoicing](app:/invoices).
2. Read **Owed to you**: what is **Overdue**, what is **Not yet due**, and what was **Invoiced in** and **Received in** this month.
3. Work down **To do**: each entry says what to do, for how many, and has a button that opens it. When nothing is left it reads **You are all caught up.**
4. Below, choose **Open**, **Overdue**, **To confirm**, **Paid** or **Credit notes**, and read the list by **Customers** or by **Invoices**. **Search** finds a customer or a number.
5. Tap **New** for a single invoice, and **More** for **Paid and closed invoices**, **My own invoices**, **Invoice register**, **Invoice PDF template** and **How invoicing works**.

**Good to know**

- A customer with rentals up to today that are on no invoice has an entry of their own under **To do**: their name, the number of rentals, the amount and **Invoice**. The button opens a new invoice with these rentals; the customer's page shows the same line. Later dates of a repeated rental wait until their day has come.
- An invoice that was not issued by itself has an entry under **To do**; planned expenses and runs that did not go through have a second one. **Show the reasons** opens the list: the customer, the month, the reason and one button. **Open customer** leads to the missing address; back in the list, tap **Issue**. The line goes once the invoice is there. See [Invoice schedule](help:user.money.billing.schedule).
- **Invoiced in** counts the same invoices as the overview, the business analytics and the register, and takes the credit notes issued in the month off: an invoice counts in its billing month and, without one, in the month it was issued. The register opened from a figure lists the invoices behind it.
- A credit note the business owes is never counted as owed to you: it waits in **Pay out refunds**.
- Every status is a word as well as a colour: **Due today**, **Payment received · to match**, **Waiting for the customer to confirm**, **On hold**. An invoice is late from the day after its due day: only then does it count the days late, and only then is a reminder offered.
- Your own invoices are in your finances, under **My own invoices**.
- Invoices are never edited or deleted: a wrong one is corrected with a replacement.
- While the list is still being read it says **Not everything is read yet.** instead of a number, and it counts when all of it is there.
- In the menu, the number beside **Invoices** counts what waits for you in the invoices of the business. The number beside **My finances** is about your own money only.

**See also:** [Invoice the month](help:user.invoicing.month) · [Follow one invoice](help:user.invoicing.open)

<!-- anchor: user.invoicing.month -->
### Invoice the month

**Audience:** Owner · Billing administrator

The month just ended has customers still to invoice, and you issue them in one go.

<p><img src="images/user-invoicing-month--review.en.jpg" width="280"></p>

*Needs a fix*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-month.en.jpg" width="280"></p>

</details>

**Steps**

1. In [Invoicing](app:/invoices), find **Invoice** and the month in **To do**, and tap the button that reviews that month, for example **Review April 2027**.
2. Read the list: every customer with something to invoice is ticked, with the amount. **All** ticks or unticks them together.
3. A customer marked **Needs a fix** says what is missing. Tap **Fix**, complete it, and come back: the customer is read again.
4. Tap **Issue** with the count and the amount.
5. Read what happened (**Issued**, **Waits for a validation** or **Not done**) and tap **Done**.

**Good to know**

- A month whose credits exceed its charges issues a credit note: the business owes it, and it waits in **Pay out refunds**.
- A detail your business is missing is said once, on top, with one **Fix**; nothing is issued until it is complete.
- What was not done stays in **To do**, and **Retry for these** tries again without issuing anything twice.
- Somebody who left stands in the list too, with “Was a member until” and the month, until their last month is invoiced. What is invoiced for it: [End a membership](help:user.members.leaving).
- **On no bill yet** appears above the list only while something accepted after a bill went out stands on no bill. **Put on the bill for** and the month does it for one entry, and one button does it for all sure ones. The day stays, and nothing is billed twice.
- An entry **To be checked** may stand on the bill of its month already: look at that bill first. Where nothing can be done with one tap, the line says why: no later bill comes for somebody who left, or the books of that day are closed.
- **Preview the proforma** shows a customer's invoice before it exists.

**See also:** [The Invoicing screen](help:user.invoicing.hub) · [Pay out a credit note](help:user.invoicing.refunds)

<!-- anchor: user.invoicing.new-invoice -->
### Issue an invoice

**Audience:** Owner · Billing administrator

You invoice a member for a month.

<p><img src="images/user-invoicing-new-invoice.en.jpg" width="280"></p>

**Steps**

1. In [Invoicing](app:/invoices), tap **New**. To invoice a whole month, use [Invoice the month](help:user.invoicing.month).
2. Pick the **Member** and the month. The positions come from what was tracked.
3. Switch on **Include the detailed annex (check-ins, services, payments)** if you want it.
4. Tap **Issue invoice**.

**Good to know**

- Invoices are derived from tracked data and cannot be composed by hand. The bottom line is the **Balance due**.
- A month can only be invoiced once per member, and a month still running warns you that positions may change.
- Somebody who left can be chosen for the months they were a member in. Later months are not invoiced here: write them an [invoice for goods or services](help:user.money.invoices.standalone).
- If a required detail is missing, **Complete these details before issuing** lists it (address, VAT number, exemption basis, VAT rate; also the workspace country, which must be a member state of the European Union, the United Kingdom, Switzerland or Canada).
- In this version, issuing in the app is available for workspaces in the member states of the European Union, the United Kingdom, Switzerland and Canada, including for customers abroad: a desk, an office or a room carries your VAT wherever the customer lives. Invoices to an exempt buyer, for goods abroad that do not meet [every condition](help:user.money.goods-abroad), and a reverse charge without a valid VIES check are issued outside the app with your accountant, and a general service to a customer abroad needs the customer's capacity (business or consumer) first.
- An issued invoice is signed and immutable.

**See also:** [Month-close wizard](help:user.invoicing.wizard)

<!-- anchor: user.invoicing.projects -->
### Run a customer project

**Audience:** Owner · Billing administrator

You make a project for a customer, record the work done on it, and see what it sells for and what it costs.

<p><img src="images/user-invoicing-project-desk.en.jpg" width="560"></p>

**Steps**

1. In **Sales & collections**, open [Projects](app:/money/projects) and tap **New project**.
2. Enter the **Name** and pick the **Customer**. A customer who is not in the list yet is made with **New customer**, at its end. The rest is optional.
3. Tap **Save**.

**Good to know**

- **The page of a project has three tabs.** **Overview**: where the project stands. **Work**: everything recorded, with the buttons to add. **Team**: the customer, who leads the project, the members and the suppliers. On a wide screen the page opens beside the list. While **Project milestones** is on, there is a fourth: [Milestones](help:user.invoicing.project-milestones).

<p><img src="images/user-invoicing-project-overview.en.jpg" width="280"></p>

- **What the figures mean.** **Time**: worked up to today, of the **Planned hours**. **Budget**: ready to invoice, on a draft or invoiced, of the **Budget before VAT**. **To invoice**: what can be invoiced now. **Unpaid**: invoiced and not paid, with VAT; all others are without. **Sales orders**: what the confirmed orders of this project come to, and how much of it is invoiced; it stands there once there is such an order. **Margin**: the sales and the invoiced sales orders, less the costs.
- Cost and margin are seen only with the right **Capture supplier bills**. When a cost was typed with VAT, **Not known** stands instead of the margin.
- An entry whose invoice was voided or credited in full counts as no sale and is not offered again. The page says how many there are.
- **What counts, and how often.** A supplier bill that follows a purchase order of the project is a cost once you submit it; when recorded work names the same bill, only the cost of that work counts. Documents in another currency are not in the figures, except a supplier bill whose exchange rate is recorded, and the page says how many are left out.
- **Documents**, below the figures, lists the sales orders, the invoices and credit notes to the customer, the purchase orders and the supplier bills: the newest five first, and **All documents** shows the rest. Each opens its own page. Without the right **Capture supplier bills** you see no purchase orders and no bills.
- **Order something for the project.** **New purchase order**, at the top of the overview, opens an order with the **Project** filled in; it is offered to whoever may order, while the project is open. On every draft you can choose the **Project** yourself; closed ones are not offered. The supplier's bill comes to the project through its order: name the order in the bill, under **Purchase order**.
- The **Timeline** shows what comes next and what was done last. **All work** opens the tab **Work**.
- On the tab **Work**, tap **+ Time**, **+ Sale**, **+ Purchase**, **+ Person** or **+ Event**. The project is already chosen. In the middle of your day, tap a piece of work in the [Calendar](app:/calendar): its project opens on this tab, where that work stands.
- **Who does what.** Once the business has several active members, an event and a time say who does it. An open event without anyone says **nobody yet**. In the form the field is called **Who does it**; with **Assign** you give an event to somebody else.
- **Done** on an event keeps the day it was done; **Reopen** takes that back.
- **Where an event takes place.** An event has a field **Place (optional)**, for example "Site, 12 Mill Lane". The place then stands on the line of the event, in the calendar and with the member who does it. When the event becomes time, the note of that time names the place.
- **Reserve space.** On the tab **Work**, **Reserve space** opens the [booking page](help:user.reserve.book) for the project. Choose the place and the time as always. Once the booking stands, the project shows an event with its day and its times. **Book without the project** makes a booking alone. The button is there while bookings are on and you may make them.
- **One booking, one event.** An event with a reserved place takes its day and its times from the booking: change them there, with **Open the booking**. If the booking is cancelled, the event stays and says so. If you remove the event, the booking stays. Whoever may not see the booking reads only **A place is reserved**.
- **A booking without a project.** If a booking waited for a decision, or could not be put on the project, it is listed under **Bookings without a project**. **Link this booking to the project** makes its event, once however often you ask.
- **Already busy?** When you enter an event at an hour at which that person has other work, the form says **Also planned** with that work. It is a hint; you can save all the same.
- On the tab **Team**, **Add to team** takes in a member or a supplier, with what they do. A supplier gets no account by it. Whoever may order starts a **New purchase order** from a supplier's card; the supplier and the project are already chosen.
- **The rate of a member.** While **Members' time** is on, the members of the team [record their own time](help:user.invoicing.project-time). On the tab **Team**, **Set rate** says what an hour of theirs is invoiced at. Without a rate their time counts in the hours and is not billable; a new rate counts only for time recorded from then on.
- **Time that waits.** On the tab **Work**, **Waiting for a decision** lists the time of members that nobody has accepted yet or that was returned to them. It counts in no total and comes on no invoice. While time waits, the project cannot be closed: whoever may decide accepts or declines it in [Events](app:/events).

<p><img src="images/user-invoicing-project-waiting.en.jpg" width="280"></p>

- Type a time as you say it: "2 d", "7.5 h", "1:30" or "90 min". A day is eight hours, and the field shows how it was read, for example "2 days = 16 h". A number alone is hours.
- When a freelancer does the work, pick the supplier and enter the **Cost before VAT / h** beside your price. It starts at what this supplier asked last on this project, else on any.
- **Choose the work for an invoice.** Tap **Invoice time and sales** at the top of the overview. Everything ready up to today is ticked, at most 100 lines; work with a later day stands under **Planned for later** without a tick, and a scheduled event is not offered. Below stand the **Total before VAT** of what is ticked and the **Service date**, the last ticked day. **Create draft** opens the draft; check and issue it like any invoice.
- **What you do not tick stays ready** for the next invoice. A line you take out of the draft is ready again too. Nothing is invoiced twice.
- **The supplier's bill is prepared with it.** Below the total, one tick makes a bill draft for each supplier whose work is ticked, with a line for each entry. Without the tick, you make the bill later with **Create draft** on the entry.
- That bill adds the VAT, at the rate of that supplier's last bill, else at your own standard rate. Check it against the paper before you submit it. The project goes on counting the cost you entered, also when the bill says another amount. The work of suppliers and its bills are seen only with the right **Capture supplier bills**.
- **Not billable**, on a time or a sale still to be invoiced, keeps it off every invoice; its cost still counts. The form of time offers it too, for hours you work for the business itself: it then asks for no price. **Billable** takes that back; time without a price is asked for one first. Once the work is on a draft, neither is offered.
- **Goods on a sale.** Where you keep stock, **Sold from stock** in the form of a sale fills in the name, the unit and the price of one unit, with or without VAT as the item is priced. The price is the one set for the day of the sale: another day asks for it again, unless you typed your own. The goods leave the stock with the invoice.
- **A price with the VAT in it.** If your business charges VAT, switch on **The price includes tax** under the price when you agreed an amount with VAT. The next entry starts with the same choice. The entry says **incl. VAT** beside the price; in the file and on paper it stands in a column of its own, **Price incl. VAT**. For example, 120 hours at 50.00 with 20 % VAT in it are 6,000.00 on the invoice, and the project counts 5,000.00 before VAT. The rate of a member and the price of a milestone are always before VAT.
- **Close project**, at the top of the overview, ends the work: nothing can be added or invoiced any more, and everything stays readable. While work is still to be invoiced or on a draft, the project stays open and says how much is left: invoice it or mark it **Not billable**, issue the drafts, then close. **Reopen** takes the closing back.
- **Start** is today until you change it. Give the **End** or a **Duration** in days, weeks or months: the one you typed last counts and works out the other. A new start leaves the end where it is.
- **More** in the form holds the category, the **Lead** (an active member, once there are several) and, with the right **Capture supplier bills**, the **Cost budget**. When the business charges VAT, two more stand there: the **Kind of service**, which decides which country's VAT applies for customers abroad, and the **VAT rate** of the invoice drafts.

<p><img src="images/user-invoicing-project-more.en.jpg" width="280"></p>

- **Work on a building abroad.** Such work is taxed where the building stands, not where the customer lives. Choose **Work on a building or land** as the **Kind of service**, and a country field appears: **Country of the building**. It starts with your own country; at home nothing changes. For another country, switch on **The customer owes the VAT in this country** once you know that this is so. The invoice drafts of the project take both over.
- **An example.** A painter in Cologne paints an office in Strasbourg for a French company, for 1,200.00 before VAT. The painter chooses France and switches on **The customer owes the VAT in this country**. The invoice comes to 1,200.00, without VAT.
- **Not confirmed, or a private customer.** The project can be saved, but its invoice is not issued. Confirm it on the line, or correct the country. A private customer cannot be invoiced this way: you may have to register for VAT in that country. The app registers you nowhere and gives no VAT rate of another country. When in doubt, ask a tax adviser before you invoice.
- **Another customer, country or kind of service** takes the confirmation back. Look at it again and switch it on anew.
- **New category** under **More** makes one, for whoever may change the settings of the business. To add or rename one later, open **Settings**, then **Master data**, then **Service categories**. A project from before keeps its own words until you pick a category.
- To change a project, tap **Edit project** on the overview. If the change is refused, for example because a new period would leave recorded work outside it, the form says why and keeps what you typed.
- **When somebody else changed the project meanwhile.** Changes to different fields both stand. If you both changed the same field, the form names it and saves nothing. Tap **Save** again to file what you typed, or **Load the project again** to see what stands now; what you typed is then gone.

**See also:** [Issue an invoice](help:user.invoicing.new-invoice)

<!-- anchor: user.invoicing.project-time -->
### Record your time on a project

**Audience:** Member · Administrator · Owner

You worked on a project and want your hours to count for it. You time them or enter them yourself, and you see whether they were accepted. The page shows you no rate and no customer.

<p><img src="images/user-invoicing-project-time.en.jpg" width="280"></p>

**Steps**

1. Open [Time](app:/time) in the menu and tap **Start**.
2. Tap **Stop** when you are done. Your time now says **Not saved yet**.
3. Tap **Finish** on that time. Check the **Project**, the **Day** and the **Duration**, and say under **What did you do?** what the work was.
4. Tap **Save**.

Without a timer, tap **Record time** beside **My time** and fill in the same form. Enter the **Duration**, for example "2 h" or "1:30"; **Start time (optional)** keeps the hour you began. If you are on the team of one project only, it is chosen already.

**Good to know**

- **While the timer runs.** Tap **Enter project and work** to say what it is for, or do it later at **Finish**.
- **The same work again.** **Continue** on a time, or on an event under **My assignments**, starts a new timer for that work. A timer that runs ends at that moment and waits as **Not saved yet**.
- **On this device only.** The timer is kept on the device you started it on, and goes on while the app is closed. **Start** and **Stop** need no connection; **Save** does.
- **Discard** removes a time you have not saved, for good.
- **Before you save.** Nobody else sees the time, and it counts for nothing.
- **Who can record.** **Time** stands in the menu while **Members' time** is on under [Features](app:/features), for whoever has the right **Record own time on projects**. The form offers the open projects whose team names you. If you have no rate there, the form says that this time is recorded as not billable; whoever looks after the project can give it a price later. If you issue invoices yourself, you need to ask nobody: with no open project of yours, **Add me** on the page puts you on one at your rate, or **New project** makes the first. Where only the rate is missing, the form has **Set rate** beside that line, and what you typed or timed stays.
- **A room for your work.** **Reserve space** on the page **Time** opens the [booking page](help:user.reserve.book); your booking becomes one of **My assignments**. **Link this booking to a project** does the same for a booking you made before. Time you record from it takes its day and its times from the booking.
- **What the form refuses.** A day still to come, a day outside the dates of the project, and more than 24 hours in one entry. It says so at the field, before anything is sent.
- **Until it is accepted.** Under **My time** it says **Waiting for a decision**; **Take back** returns it to you. A time that is declined, or that nobody answers for seven days, comes back too: it says **Not counted yet: correct it or remove it**, with the reason if one was given. Tap **Correct and send again** or **Remove**: until then it counts for nothing.
- **Accepted** time counts for the project, and you can no longer change it. Where your business asks for no decision, your time is accepted as soon as you save it.

**See also:** [Accept or decline a request](help:user.collaborate.accept) · [Run a customer project](help:user.invoicing.projects)

<!-- anchor: user.invoicing.project-schedule -->
### Plan a project

**Audience:** Owner · Billing administrator

You want to know when a project can end, and which task decides it. The schedule draws the tasks, what waits for what, and the milestones.

**Steps**

1. Open a project and tap **Schedule**.
2. Tap **New task**. Say **What is to be done** and how many **Working days** it takes; 0 makes it a milestone. Under **Starts after**, choose the tasks it waits for.
3. Read above the chart when the project ends. A task marked **Decides the end date** moves the end with every day it takes longer; the others show their **Days to spare**.
4. Drag a task to another day, pull its end, or drag it onto another task to start after that one. Everything that waits for it follows while you hold it. **Undo** takes the change back.

**Good to know**

- Work is planned on the days your business is open. **Not before** keeps a task from starting too early.
- The schedule holds tasks and milestones. An event with its day and its **Place (optional)**, such as a site meeting, stands on the tab **Work** and in the [Calendar](app:/calendar).
- A milestone can carry the day you **Promised for**; when it moves later, the chart keeps showing that day. The **End** of the project is its **Deadline** in the chart.
- When a task is done, enter **Really began on** and **Really ended on**: what waits for it is planned from these days.
- The schedule is there once **Project schedule** is on, under [Features](app:/features). **Save as calendar file** hands its days to Outlook, Apple Calendar or Google Calendar.

**See also:** [Run a customer project](help:user.invoicing.projects) · [Day, week, month and list in the Calendar](help:user.reserve.calendar-views)

<!-- anchor: user.invoicing.project-milestones -->
### Milestones and fixed prices

**Audience:** Owner · Billing administrator

You agreed with a customer what a project delivers and by when, perhaps each part for a fixed price. Milestones say how much is delivered, and put the price on an invoice once the part is done.

**Steps**

1. Switch on **Project milestones** under [Features](app:/features). A project's page then has the tab **Milestones**.
2. Open a project, tap **Milestones**, then **Add the first milestone**.
3. Say under **What is delivered** what it is. The day under **Due** lies within the dates of the project; you may leave it out.
4. Give it a **Weight**, a whole number. The line below says how many percent of the project that is today.
5. If you agreed a price, enter the **Fixed price before VAT**. Switch on **The customer accepts it** when nothing is invoiced before the customer says yes.
6. When it is done, tap **Mark as achieved**, and later **Record acceptance** if the customer accepts it. Then tap **Review** to put the price on an invoice.

**Good to know**

- **How much is delivered.** The overview shows the weight of the milestones achieved against the weight of all, and which one comes next. A milestone with three times the weight counts three times as much.
- **What the price includes.** Time recorded for a milestone with a price belongs to that price and is not billed. Switch on **Invoice it beside the price** for an hour that comes on top. When you set a price later, the app says how many open hours now belong to it.
- **Which work it is for.** The form of new time, events and sales asks for the milestone. For work that stands, tap **Choose milestone** on its card. The choice of what goes on an invoice lists the work by milestone.
- **Once it is on a draft or an invoice**, the price and the acceptance stay as they are. Take it off the draft to change them.
- **Open again** takes an achievement back. **Archive** puts a milestone aside, **Restore** brings it back. **Remove** is there only while it was never achieved and no work names it.
- **Closing the project.** While a milestone with a price waits for the customer, the project stays open and says so.
- A milestone with a day also stands in the calendar for whoever invoices, and as a mark on the **Schedule**. The milestones you plan as tasks there are separate: they decide when the project ends.

**See also:** [Run a customer project](help:user.invoicing.projects) · [Plan a project](help:user.invoicing.project-schedule)

<!-- anchor: user.invoicing.project-report -->
### The work of a project as a report

**Audience:** Owner · Billing administrator

You want to know what was done on a project in a week or a month, by whom and for which part, or bill it. The list of the work answers it: narrow it, read what it comes to, then print it, export it or invoice it.

**Steps**

1. Open a project and tap **Work**.
2. Narrow the list: tap **This week**, or **All dates** to choose the days. **Person**, **Milestone**, **Kind** and **State** narrow it further. On a phone these are behind **Filter**, which shows how many are set.
3. Read the totals above the rows: **Hours**, **Billable hours** and **Net sales**.
4. Tap **Print (PDF)** for a sheet with these rows and their totals, or **Export (CSV)** for a file a spreadsheet opens.
5. To bill, tick the work and tap **Invoice selected**. The choice of what goes on the invoice opens with these rows ticked.
6. **Clear filters** brings the whole list back.

**Good to know**

- **The totals are of the rows shown**, not of the whole project. Without a filter they are the figures of the overview.
- **By work day.** Work counts on the day it was done, not on the day it was recorded or invoiced. What is planned for a later day is not counted; a line below says how much it is.
- **Only finished work can be ticked**, that is work in the state **To invoice**. A row that cannot be ticked says why.
- **Milestone** is there while the business uses milestones. A filter for a milestone or a person that is gone says so and leaves the list empty.
- **Who sees what.** **Print (PDF)** and **Export (CSV)** need the right **Export accounting and data**. **Cost before VAT** and the work of suppliers are there with the right **Capture supplier bills**, on the page, in the file and on paper. Look at the columns before you give a sheet to a customer: it shows your costs if you may read them.
- The address of the page keeps the filters: a link you share opens the same list for whoever may see it.
- **For your own time**, the page **Time** has the same choice of days. It says how many hours of the days shown count; time that still waits for an answer does not.
- **Across all projects**, [Business analytics](app:/bi) shows **Hours on projects** and **Margin of the projects** for the period you choose, and a line leads to its project. The margin needs the rights to see finances and to capture supplier bills. An invoice counts there whole, also its lines typed by hand, so the margin can differ from the one on the page of the project.

**See also:** [Run a customer project](help:user.invoicing.projects) · [Milestones and fixed prices](help:user.invoicing.project-milestones) · [Record your time](help:user.invoicing.project-time)

<!-- anchor: user.invoicing.open -->
### Follow one invoice

**Audience:** Owner · Billing administrator

You open an invoice and see where it stands, what happened and the one thing to do now.

<p><img src="images/user-invoicing-open--history.en.jpg" width="280"></p>

*What happened*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-open.en.jpg" width="280"></p>

</details>

**Steps**

1. In [Invoicing](app:/invoices), tap a customer, then the invoice (or tap it in the list by **Invoices**).
2. Read the top: what is open of the total and when it is due, or **Paid in full**.
3. Read **What happened**: issued, whether it was sent by e-mail and when, the due date, each reminder, a payment the customer declared, the payment.
4. Use the action at the bottom: **Payment received**, **Share reminder** with its level, **Confirm payment**, **Match the payment** or **Pay back**.
5. Tap **More** for the PDF (**View the PDF**, **Download the PDF**, **Share the PDF**), **Hold reminders**, **Match a payment** and the **Corrections**: **Correct with a replacement**, **Cancel this invoice, issued by mistake**, **Write off the rest**.

**Record a payment.** The customer pays at the counter or the money is on your account: tap **Payment received** on the invoice. The **Amount** is what is still due, the **Day** is today; change either when it differs, but the day is never later than today. The payment counts on that day, also in the VAT return, as long as the month is open and its return is not filed; otherwise it counts from today. It never counts before the day of the invoice. Choose **How it was paid**: **Cash**, **Card**, **Bank transfer**, **Cheque** or another way; the way agreed on the invoice, or the one used last, is already chosen. **Add a note** if you need one, then tap **Save**. The invoice of an order is paid in the same way, on its own page.

**A part of it, or more than is due.** Before you save, the form says what the amount leads to: **The invoice is paid**, how much stays due, or how much stays as a credit of the customer. After a part, **Payment received** stays on the page for the rest. A credit pays another invoice once you match it.

**When the payment waits.** Without a validation rule for payments, a payment you record for a customer counts at once. With one, it can wait: the page then says **Waiting for the customer to confirm**, or **Waits for a second approval** when the customer has no login. The second person finds it under **Waiting for your confirmation**, see [Accept or decline a request](help:user.collaborate.accept). A payment on your own invoice waits for somebody else, who taps **Confirm payment** or **Not received** on the invoice; if you are an owner and the rule says **The owner may validate their own** and asks one person only, or nobody else can decide, it counts at once. While a payment waits, no other one can be recorded on that invoice.

**Good to know**

- **By e-mail** sends the invoice to the address on the customer's billing record. Where that names none, it goes to the address of the customer's account or, for a member without an account, to the one in the profile you keep for them. **Send again** sends it once more, to the address that stands there then. Reminders go to the same address. An e-mail the provider accepted is not proof it was read.
- Where the page says that the customer has no address, or that an address is not complete, **Enter the e-mail address** opens the record it is entered on. A customer with an account keeps the address themselves.
- From the test side the invoice goes to you, not to the customer, and the page says so before you send it: see [What a test space is for](help:user.advanced.test-space).
- On hold, no reminder goes out until you release it.
- While a further payment waits for approval, no reminder goes out, neither shared nor by e-mail, and **Write off the rest** is not offered. The page says why. Refuse the payment, and both come back.
- A replacement or a cancellation is offered while nothing is matched to the invoice, **Write off the rest** once part of it was paid. An invoice is never edited. If its goods have left, the cancellation asks where they are: see [Goods of a cancelled invoice](help:user.money.invoices.goods-cancelled).
- A customer who says they paid waits for you: check your bank, then **Confirm payment** or **Not received**. Only a person who may decide it now has these buttons; everybody else reads **Waits for a second approval**.
- **When an approved payment does not pay its invoice.** You read at once which invoice stays open and why: nothing was left of the payment for it, the payment is in another currency, or the invoice was already matched, cancelled or part of another one. While the invoice waits, it also stands under [What needs you](app:/attention), for a payment made online too, and on its own page, where **Match the payment** opens the customer's payments. Only people who may issue invoices see it there.
- **Tax rules applied**, folded under the amounts, names the dated tax rules the invoice or credit note was made under: the rule, the day its version starts and the day it was read on. A credit note names those of the invoice it corrects. An older document has no such part. To print the lines, put the `tax_rules` field in your invoice design; no ready-made design prints them.

**See also:** [Share the reminders](help:user.invoicing.reminders) · [Match a payment received](help:user.invoicing.payments)

<!-- anchor: user.invoicing.reminders -->
### Share the reminders

**Audience:** Owner · Billing administrator

Reminders are shared by hand in your space, and some are due.

<p><img src="images/user-invoicing-reminders--queue.en.jpg" width="280"></p>

*Reminders to share*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-reminders.en.jpg" width="280"></p>

</details>

**Steps**

1. In [Invoicing](app:/invoices), find **Share reminders by hand** in **To do** and tap **Share reminders**.
2. Each line names the customer, the amount and how late it is, with its level (Reminder 1, …). **Preview** shows the letter.
3. Tap **Share** on a line and send the letter the way you choose; the button below the list shares the next one.
4. Where the customer has an e-mail address, **Send by e-mail** sends it; a button at the end e-mails every line that has an address.
5. Tap **Done** when the queue says what was shared.

**Good to know**

- A reminder is recorded on its invoice only when it was really shared or sent. A share you closed records nothing.
- If money received is not assigned yet, the queue asks you to check it first (**Check first: money received and not assigned**): the customer may have paid.
- When reminders go out by themselves, this entry is not in **To do**; **Rules** sets how they work.
- **Match** opens the payments of that customer as a page over the reminders; Back returns to them as you left them.

**See also:** [Reminder rules](help:user.money.reminders.rules) · [Automatic reminders](help:user.money.reminders.automatic)

<!-- anchor: user.invoicing.payments -->
### Match a payment received

**Audience:** Owner · Billing administrator

A payment is already on the customer's account, for example from the bank statement, and you say which invoices it pays. To record money that comes in for one invoice, use **Payment received** on the invoice: see [Follow one invoice](help:user.invoicing.open).

<p><img src="images/user-invoicing-payments--payment.en.jpg" width="280"></p>

*Payments to match*

<p><img src="images/user-invoicing-payments--assignment.en.jpg" width="280"></p>

*Assign to invoices*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-payments.en.jpg" width="280"></p>

</details>

**Steps**

1. In [Invoicing](app:/invoices), find **Match payments** in **To do** and tap **Match payments**, then **Match** on the customer.
2. **Payments to match** shows each payment received with the invoices it may pay; **Same amount** marks the one that fits.
3. Tap that invoice to match it, or **Assign to invoices** to share one payment over several.
4. In **Assign to invoices**, tick the invoices and check the amounts; the oldest is paid first. Tap **Assign to invoices** to confirm.

**Good to know**

- What is left of the payment stays as credit for the customer, and the sheet says how much.
- An invoice paid in part needs a note.
- A match may wait for a second approval when a rule asks for it. Until then, a credit it kept from an overpayment is in the customer's balance but pays nothing. Rejecting the payment takes that credit back and opens the invoice again.
- Once approved, a person assigns that credit to an invoice; no monthly invoice deducts it by itself. A payment whose credit already pays an invoice cannot be rejected until that is undone.
- Nothing is recorded when something changed meanwhile: the page reads the payment again and says why.
- **Payments to match** is a page with its own address: Back returns to where you came from. After the last payment it stays open and says that nothing is left to match.

**See also:** [Follow one invoice](help:user.invoicing.open) · [A customer's page and statement](help:user.invoicing.customer)

<!-- anchor: user.invoicing.refunds -->
### Pay out a credit note

**Audience:** Owner · Billing administrator

The business owes a customer money back on a credit note, and you record that it was paid out.

<p><img src="images/user-invoicing-refunds--refund.en.jpg" width="280"></p>

*The business owes this refund*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-refunds.en.jpg" width="280"></p>

</details>

**Steps**

1. In [Invoicing](app:/invoices), find **Pay out refunds** in **To do** and tap **Pay out refunds**.
2. Tap the customer, then the credit note: it reads **Refund owed** and **The business owes this refund**.
3. Tap **Pay back**, check the amount, the day and the way, then tap **Pay back**. [Pay back a credit note](help:user.money.invoices.pay-back) explains the form.

**Good to know**

- A credit note is never counted in **Owed to you**.
- Once everything is paid back, the credit note reads **Refunded** and leaves **To do**.

**See also:** [Invoice the month](help:user.invoicing.month)

<!-- anchor: user.invoicing.customer -->
### A customer's page and statement

**Audience:** Owner · Billing administrator

You want everything about one customer: what they owe, their invoices and a statement to send them.

<p><img src="images/user-invoicing-customer--balance.en.jpg" width="280"></p>

*Owes*

<p><img src="images/user-invoicing-customer--story.en.jpg" width="280"></p>

*Story*

<details>
<summary>Full screenshot (English)</summary>

<p><img src="images/user-invoicing-customer.en.jpg" width="280"></p>

</details>

**Steps**

1. In [Invoicing](app:/invoices), tap the customer.
2. Read what they **Owes**, or **Nothing owed**, and any credit: payments no invoice has taken yet. What they keep of a cancelled invoice stands there as **Delivered, not invoiced**: see [Goods of a cancelled invoice](help:user.money.invoices.goods-cancelled).
3. Read **Invoices** and the **Story**: issued, paid, reminders shared, payments declared.
4. Tap **Statement of account** for the open items as of today, or **Statement for a period** for the movements between two dates with the opening and closing balance.

**Good to know**

- A statement is in one currency; with several, you choose which.
- With nothing open, there is no statement as of today to print.
- In a statement for a period, balances before the first recorded day are reconstructed from today's records, and the statement says so.
- A payment stands on the day the money came in. So the statement of an earlier day, printed again, can show a payment you have entered since.

**See also:** [Match a payment received](help:user.invoicing.payments)

<!-- anchor: user.invoicing.wizard -->
### The month-close wizard

**Audience:** Owner · Billing administrator

One guided path for the money routine: issue, send, remind, register payments, match and close.

<p><img src="images/user-invoicing-wizard.en.jpg" width="280"></p>

**Steps**

1. In [Invoicing](app:/invoices), tap **More** and **Month-close wizard** (or open the [Invoicing wizard](app:/invoicing/wizard)).
2. Choose the run: **Start of month** (subscriptions members pay ahead, for the coming month) or **End of month** (usage, consumption and extra charges of the month just ended). The date proposes one.
3. Follow the steps: **Review**, **Issue**, **Send**, **Remind**, **Payments**, **Match**, **Close**, **Summary**.
4. Tap **Next** at each step, and **Finish** at the end.

**Good to know**

- You can untick a member to leave them out of a batch; members already covered show as done.
- **Summary** lists what the run did, and what is still open and whose move it is.
- A step with nothing to do says so.

**See also:** [The Invoicing screen](help:user.invoicing.hub) · [Regroup invoices](help:user.invoicing.settlement)

<!-- anchor: user.invoicing.settlement -->
### Regroup invoices into one

**Audience:** Owner · Billing administrator

A member has several open invoices and should pay a single one.

<p><img src="images/user-invoicing-settlement.en.jpg" width="280"></p>

**Steps**

1. In [Invoicing](app:/invoices), tap **More** and **Regroup invoices into one**.
2. Choose at least two open invoices of the same member.
3. Confirm. You are asked whether to attach the regrouped invoices.

**Good to know**

- The new invoice is what is owed and chased. The originals stay readable behind it.
- Lines and VAT are carried over; the VAT declaration counts the originals once.
- An order whose invoice is regrouped shows the payment of the new invoice and leads to it. A payment is recorded on the new invoice, not on the originals, and nobody is reminded of an original. In **My businesses** the new invoice counts among the unpaid and overdue ones, the originals no longer do.
- What an invoice was written for follows the new invoice too: once that one is paid in full, a pass is valid, an appointment that waited for its deposit is confirmed and a place in a class is booked. A part payment changes nothing yet.

**See also:** [Open invoices](help:user.invoicing.open)

<!-- anchor: user.invoicing.shared-expense -->
### Distribute a shared expense

**Audience:** Owner · Billing administrator

A cost shared by the community is split among members.

<p><img src="images/user-invoicing-shared-expense.en.jpg" width="280"></p>

**Steps**

1. Open [My finances](app:/money) and tap **Distribute an expense**, beside **Purchases**.
2. Describe **The expense**, then choose **Split by**: **Equal**, **Subscription**, **Usage** or **Custom key**.
3. Check the **Shares**, untick anyone to **Leave out**, and tap **Book the shares**.

**Good to know**

- Once booked (after validation, if a rule asks for it), the shares land as lines on each member's next usage invoice.
- **Reversal — give back as credit notes** returns the money.
- **Remember this rule** proposes the adjusted rule again next month.

**See also:** [The month-close wizard](help:user.invoicing.wizard)

<!-- anchor: user.money.reminders.rules -->
### Reminder rules

**Audience:** Owner · Billing administrator

You decide when and how often an overdue invoice is chased.

<p><img src="images/user-money-reminders-rules.en.jpg" width="280"></p>

**Steps**

1. In [Invoicing](app:/invoices), tap **More** and **Reminder rules**.
2. Set **Number of reminder levels**, **Days to pay before the first reminder** and **Days between reminders**.
3. Tap **Save**.

**Good to know**

- Reminders print the payment mentions you set up.
- A reminder is recorded for the invoice and shows as a **Reminded** badge.

**See also:** [Automatic reminders](help:user.money.reminders.automatic) · [Payment terms](help:user.money.legal.payment-terms)

<!-- anchor: user.money.reminders.automatic -->
### Automatic reminders

**Audience:** Owner · Billing administrator

You want reminders to leave on their own.

<p><img src="images/user-money-reminders-automatic.en.jpg" width="280"></p>

**Steps**

1. Open **Reminder rules** from **More** in Invoicing.
2. Switch **Automatic reminders** on.
3. Tap **Save**.

**Good to know**

- Once a day, invoices past their recorded payment term get their next level, for the amount still outstanding.
- Never while a payment is pending or the invoice is on hold. Invoices without a recorded term are left to you.
- Off: you send each reminder yourself.
- When it runs: each morning on the server where the installation schedules jobs, otherwise when an administrator opens Finances. Your server operator knows which applies.
- A server accepting a push request does not prove that a device received it. The delivery outcome stays unknown when the push service does not disclose device delivery; the reminder remains recorded and the amount owed is unchanged.

**See also:** [Reminder rules](help:user.money.reminders.rules)

<!-- anchor: user.invoicing.register -->
### The invoice register

**Audience:** Owner · Billing administrator

All invoices in one sortable list.

<p><img src="images/user-invoicing-register.en.jpg" width="280"></p>

**Steps**

1. Open [Invoice register](app:/invoice-register).
2. Pick the **Year** or **All years**.
3. Sort by **Number**, **Date**, **Name** or **Amount**; the total is at the bottom.

**Good to know**

- Members see their own; people who issue invoices see the workspace.
- The accounting export starts here.

**See also:** [Accounting exports](help:user.invoicing.accounting-export)

<!-- anchor: user.money.accounting-journals -->
### Your accounting journals

**Audience:** Owner

Your accountant's software knows your journals by its own codes, and you want every export to use them.

<!-- image: user-money-accounting-journals -->

**Steps**

1. Open [Accounting & VAT](app:/money/accounting) and tap **Accounting journals**.
2. For **Sales**, **Bank**, **Purchases** and **Miscellaneous operations**, enter the **Code** and the **Label** your accountant uses.
3. Tap **Save**. **Use the standard codes** puts the country's standard codes back.

**Good to know**

- Every accounting export the app writes uses them: the FEC, the generic journal, the SAF-T ledgers and the printed books.
- A code has no line break, tab or |, and two journals never share a code; the form says which field to fix.
- A changed code also changes the entry numbers of a period you export again.
- Deliveries to Pennylane and Business Central use these codes too; the journal must exist there under the same code.

**See also:** [Accounting exports](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.accounting-export -->
### Accounting exports

**Audience:** Owner · Billing administrator

You hand the year's invoices and payments to your accountant.

The files written from the books hold the closed days of the till. The list for your accountant (CSV) has a line for each closed day and VAT rate and one for each correction; an invoice paid at the till is in it once, as the invoice. The other files made from invoices hold no sale at the till: before you choose a file, the app says how many are missing and their total. A day you have not closed is not in the books or in the list yet, and the folder for your accountant says so. If you sell only at the till, you get your files too: they are for the newest year with an invoice or a sale at the till.

<p><img src="images/user-invoicing-accounting-export.en.jpg" width="280"></p>

**Steps**

1. Open [Invoice register](app:/invoice-register) and tap **Accounting export**.
2. In **Export for accounting**, choose a format, such as **FEC (France, required in an audit)**, **SAF-T (XML, international)**, **Accounting CSV**, **Audit trail** or **Year archive (zip)**. The list depends on your country; a few countries add their own, such as **DATEV (Buchungsstapel)**.
3. In **Before you save**, read the check, then tap **Save file and report**. If you keep a book in DesKilo, the accounting CSV first shows [whether the year adds up](help:user.money.accounting.period-check).

**Good to know**

- With the accounting CSV, differences go out only after you tick that you have seen them. If the books changed since the check, run it again. Its result is in the folder as `period-check.json`.
- Each format says what it claims. "For your accountant to import and review — not a filing" is not a tax return.
- DesKilo keeps no double-entry ledger: the files are rebuilt from invoices and payments, and your accountant completes them.
- A file is blocked until problems in the source are fixed. The message names what is missing, and its button opens the page where you enter it. When there is no button, the message says why, for example that the page is closed to you.
- Some formats note that DesKilo is not certified software in your country.
- The documents in the year archive are printed with your own invoice template. If the template cannot be read, no archive is saved, and **Try again** starts it once more.
- **France e-reporting (B2C, international, payments)** is made for one month. When there are several, choose it in **Month of the report**: it lists the months with a sale or a payment to report, and the latest is already chosen. DesKilo writes the file and sends nothing.
  - Goods stand in the month of their delivery and services in the month of their invoice, also when one invoice holds both. Money for services stands in the month it came in, so a month with only a payment has a report too.
  - When money came in for an invoice with goods and services, the month of that money has no report yet: the message names the invoice.
  - A deposit from a private person stands among the payments of the month it came in, and the sale later states only the rest. A deposit from a business abroad stands among the sales, on the day of its invoice.
  - If you chose **On invoices (accrual)**, the report lists no money for services, and a deposit counts on the day of its invoice.
  - The report of an earlier month, made again, now also shows services that were missing before. Compare it with the file you handed on.

**See also:** [VAT account](help:user.money.vat.account) · [The invoice register](help:user.invoicing.register)

<!-- anchor: user.money.accounting.period-check -->
### Does the period add up?

**Audience:** Owner · Billing administrator

Before figures go to your accountant, you see whether a period adds up: what customers owed at the start, what moved it, and what they owe at the end.

What you sell at the till is not part of the check yet. Beside the result, also when everything adds up, you read how many sales are missing and their total; the day report has the figures for the books.

**Steps**

1. Open [Accounting & VAT](app:/money/accounting) and go to **Does the period add up?**.
2. Tap the dates to choose another period, then tap **Check this period**. A large business waits a few seconds.
3. Read the first line, then the table of each currency, then the differences. Tap a line to open its document.

**Good to know**

- Five parts are checked: **Customer balances**, **Entries in the books**, **Provider payments**, **Standing checks** and **Sent to the accountant**. The period adds up only when all five do.
- **Not checked** means that a part could not be read. It never means that the part is right. Run the check again, or choose a shorter period.
- **Known and correct** lists what looks unusual and is right, such as a tax that belongs to another month.
- **To be clarified** lists what somebody has to choose or to ask, such as a payment provider whose fees have no choice yet. It is not counted as a difference.
- **Not recorded** beside **Sent to the accountant** means that accounting periods and accounting systems are both switched off. It is a setting, not an error.
- The check also names an invoice when a closed period holds another amount received than the payments of those days. You decide: reopen the period with a reason and export it again, or have your accountant book the difference in an open period. Too much in the closed period: customers debit, bank credit. Too little: the other way round.
- A payment counts on the day the money came in, also when you enter or approve it later, as long as that month is open and its VAT return is not filed. Otherwise it is booked on the day you enter or approve it, and its text in the books names the day the money came in.
- An owner closes a period under **Accounting periods** with **Close a period**, once its last day is over in your business: a month can be closed from the first day of the next one. The first day opens after the last closed period, and yesterday is the last day you can choose.
- The check only shows. It repairs nothing and books nothing.
- With several sites, the entries and the exports cover the chosen site only. The other parts cover the whole business.

**See also:** [Accounting exports](help:user.invoicing.accounting-export) · [Transfers](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.transfers -->
### Transfers: the digital link to your accounting system

**Audience:** Owner · Billing administrator

You keep your VAT records in another accounting system, and you need to show how the figures got there, for example under UK Making Tax Digital.

**Steps**

1. Open [Accounting & VAT](app:/money/accounting) and tap **Accounting systems**.
2. Read **Transfers**: every file handed out and every document delivered to a connection in the period, each with the SHA-256 of what was carried.
3. Hand the **Accounting CSV** to your accountant. Its `report.json` quotes the Transfers list of the year.

**Good to know**

- A digital link is a file or a connection delivery recorded in **Transfers**. Typing figures into the other system by hand is not a digital link.
- The SHA-256 proves that the file the other system received is the one DesKilo handed out.
- An empty list says "Nothing was handed out or delivered in this period."

**See also:** [Accounting exports](help:user.invoicing.accounting-export) · [Where the records are kept](help:user.invoicing.records-location)

<!-- anchor: user.invoicing.accounting-maps -->
### Mapping your records to the accounting system

**Audience:** Owner · Billing administrator

You deliver documents to Pennylane or Business Central, and the other system needs to know which of its accounts, tax codes and customers stands for each of your records.

**Steps**

1. Open [Accounting & VAT](app:/money/accounting), tap **Accounting systems**, then the mappings of the connection.
2. Tap **Add a mapping** and choose **What is mapped**: an account, a tax code, a customer or an item.
3. Pick the record from your own books: the **Role in the books** of your chart of accounts, the **VAT rate**, or the **Member, site or supplier**.
4. Give the **Code in the system** (or its identifier) the other system uses, then save.

**Good to know**

- You never type a key. The app derives it from the record you picked, so a renamed record keeps its mapping.
- A VAT rate keeps its mapping when its percentage changes; a document is delivered with the code of the rate in force on its date.
- A role is offered only if your chart of accounts has an account behind it.
- A mapping whose record was switched off, deleted or never matched is listed with **Retired — map it again**, **No longer there — map it again** or **Not linked to a record — pick one**. It is still read when documents are delivered; open it and pick a record to map it again.

**See also:** [Transfers: the digital link to your accounting system](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.chart-of-accounts -->
### The books

**Audience:** Owner · Billing administrator

You keep the books in DesKilo, or your accountant does, and you want the files of the year with every document in them.

**Steps**

1. Open [Books](app:/money/accounting/chart) under **Cash & accounting**, or from its card on the **Master data** page. The page shows four steps with their state and opens at the first one to do. With several sites, pick the site in the bar.
2. Answer **Who keeps your books?**: **I do, here** or **My accountant does**. The issuer, the currency and the start of the year are filled in; **Change** shows them. **I do, here** also adds the suggested accounts.
3. Under **Accounts**, tap **Add an account**, or tap an account to edit it. Under **Entry kinds**, tap **Change** beside a kind, pick the account and the day it holds from, and save.
4. Under **Journals and export**, tap a file. A file that cannot be made says why, with a button to the step that puts it right.

**Good to know**

- The accounts apply from the start of the year that holds your first document. If yours start later, the page counts the documents left out and offers **Apply the accounts from** that day. A closed period is never changed.
- Goods and services can have their own accounts. Once **Sale of goods** and **Purchase of goods for resale** have an account, invoice lines that sell goods and purchases marked **Goods for resale** go there; without one they stay with revenue and stock.
- No journal is written while the books hold none of the year's documents: the page says how many are missing.
- Once an entry kind books to an account, its code, type and postings stay as they are. An account no entry kind uses can be removed.
- A change holds from its day and rewrites nothing booked before.

<!-- anchor: user.money.accounting.provider-fees -->
### Fees of payment providers

**Audience:** Owner · Billing administrator

A payment provider keeps a fee from each payment. You say once for each provider how that fee is taxed, and the books follow.

**Steps**

1. Open [Books](app:/money/accounting/chart) and choose **Fees of payment providers**. A provider without a choice shows **Open**.
2. Tap the provider and choose one of the three kinds. The contract or the provider's invoice tells you which.
3. Check the day under **Holds from** and save. The app proposes the first day whose books are open.

**Good to know**

- **Service from abroad, VAT owed by us**: the VAT is added to the fee, owed and deducted.
- **With VAT on the provider's invoice**: the VAT is contained in the fee. The expense is the fee without the VAT.
- **Free of VAT**: the whole fee is an expense.
- A business that charges no VAT posts every fee as an expense without VAT, whatever is chosen. When the business starts or stops charging VAT, each fee follows the status of its own day.
- Until you choose, the fee counts as a service from abroad, and the check of a period names the provider.
- A later choice leaves the earlier days as they are. A day in or before a closed period is refused. Months that were closed or exported before this choice existed keep their figures.
- Fees in another currency than your books are not posted. The check of a period names the provider and the amount.

**See also:** [Does the period add up?](help:user.money.accounting.period-check) · [The books](help:user.invoicing.chart-of-accounts)

<!-- anchor: user.invoicing.records-location -->
### Where the records are kept

**Audience:** Owner · Billing administrator · Operator

Some countries say where a business keeps its books, and you want to know what the app states about yours.

**Steps**

1. Open [Books](app:/money/accounting/chart) and choose **Who keeps the books**.
2. Read **Where the records are kept**, next to the retention periods.
3. For a Canadian business whose records are kept outside Canada, enter **CRA authorisation to keep records outside Canada** in the workspace settings, under **Records location**.

**Good to know**

- The operator of the installation declares **Country where this installation keeps its data**, as the hosting contract states it. The app never guesses it. Undeclared, the tile says so and states no location.
- Canada keeps books in Canada unless the CRA authorises another place; Germany keeps electronic books in the EU. The tile warns when the declared country does not fit.
- A British, Irish, Canadian or US archive carries its tables with a `tables/README.txt` that describes every table and column in English, and says where the records are kept.

**The till in the books**

- A day at the till stands in the books once its day report exists: one entry with the cash, the card receipts, the sales, their tax and a difference in the count. A till without sessions has no day report: its sales are booked when the day is over. **A day that is not closed is not in the books**; **Does the period add up?** names it with its till.
- A sale is booked on its own day, also when the session is closed after midnight. A correction, and money given back in another way than in cash from the drawer, are entries of their own on the day they were made.
- **The accounts.** The till needs up to three, and only when an entry uses them: **Cash in the till**, **Card receipts on their way** and **Cash differences**. The suggested chart fills in the numbers the sources of your country agree on. You choose the account yourself in Italy and Canada for all three, in Spain and the Netherlands for card receipts, in Belgium for cash differences, in Luxembourg and Portugal for card receipts and cash differences. An export that needs an account you have not chosen names it.
- **Card receipts** stay on their account until the payout of the provider is booked.
- **An invoice paid at the till** is booked to the cash or to the card receipts, not to the bank. DATEV without a book in the app is the exception: it books such an invoice to the bank.
- **Cash put in or taken out** goes to the account of its cash reason. Set it on **Master data** › **Cash reasons**, in the field **Account in the books**, with the day it holds from. Any account but revenue is possible, so an owner's withdrawal can go to equity. Without an account the money waits on money in transit; an expense without an account is booked as a cost.
- **Money in transit** also holds the money brought to the bank, a purchase paid from the drawer with its document, and the cash of a refused sale. Each leaves it once it is matched: the money brought to the bank with its movement on **Bank**, the bill with its payment under **Bills paid from the drawer**. A till of a site that issues its own invoices posts its deposits and its drawer in the books of that site, while the bills of suppliers stand in the main books: both sums then stay on money in transit, one in each. **Does the period add up?** names what is left there, with its reason and sum.
- **In the files.** Sage 50 gets the day as journal lines without a tax code, so Sage's own VAT return does not hold the tax of the till. SAF-T for Luxembourg refuses a period with card receipts or a cash difference at the till, and says which account has no place in the official list.
- **Over a connection** a payment is sent whole or not at all. An invoice paid part in cash and part by card is not sent: the app says to enter it by hand. Until the operator has updated the server part of the connection, the entries of the till and the payments through the till or a payment provider wait: **Transfers** says so on each of them, and you deliver the period again afterwards.
- **The VAT return and the French sales report hold the sales at the till**, also of a day nobody closed. The French report gives them by day, by goods or services and by rate, with the number of receipts, and the money taken for services. A receipt for a business stops the report and is named: take the sale back at the till and make an invoice for it. The sales tax return of the United States has nothing of the till, because a receipt does not say for which state and which tax authority its tax is. Its page and the file you save name the sales and corrections left out, by number and sum, or say that they could not be counted. A business that collects sales tax and charges no VAT finds the period and the worksheet under **VAT declaration** in the menu.

**See also:** [Transfers: the digital link to your accounting system](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.accounting-state -->
### Stopping new accounting work

**Audience:** Owner · Billing administrator

You want your accounting connectors to stop taking on new work, for example when you change accountant, without losing what was already sent.

**Steps**

1. Open **Accounting systems** and read the card **New accounting work**: it says whether the connectors are **Active**, in **Servicing** or **Retired**.
2. To pause, tap **Stop new work**. To admit work again, tap **Resume new work**.
3. The owner can tap **Retire the connectors** from servicing, and **Reopen for servicing** from retired. Both ask for a **Reason**.

**Good to know**

- While nothing new is admitted you can still read the history, revoke a connection and finish deliveries that were already started.
- Retiring is refused while deliveries are still in progress; finish or settle them first.
- The card is shown only to people who manage the connectors; only the owner sees the retire and reopen actions.
- Without a decision of its own the card follows the accounting connectors setting.

**See also:** [Accounting exports](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.bi -->
### Business analytics

**Audience:** Owner · Billing administrator

You look at how the workspace performs.

**Steps**

1. Open [Business analytics](app:/bi), or **Reporting** in the menu.
2. Choose **Period length** (**Week**, **Month**, **Quarter**, **Year**), a comparison, and a grouping where offered.
3. Read the analyses by area, such as **Finance** (**Invoiced**, **Collected**) and **Space and capacity**.
4. Save a view under **Views**, or tap **Export as PDF**.

<p><img src="images/user-invoicing-bi--week.en.jpg" width="280"></p>

**Analyses shown** chooses which analyses the page shows and in what order: tick the ones you want and drag the handle of a row to move it (the arrows beside it do the same from the keyboard). Your choice is remembered for you in this workspace, on any device, and opens again next time; an address that names analyses, or a view you open, wins for that visit. **Back to the standard** clears it.

**Good to know**

- You only see analyses you are allowed to read.
- Invoiced is everything the business invoiced, the same amount on every page. An invoice counts in its billing month; one without a billing month, such as a single invoice or that of an order, in the month it was issued. A credit note is taken off in the month it was issued, and the line under the figure names it; a month that only gave back is below zero. A cancelled invoice and its credit note do not count.
- Figures of past months can change with this rule: before, some pages left out an invoice without a billing month.
- Collected is payments matched to invoices. It is not a profit: no costs are in the figure.
- What you sold at the till stands on a line of its own under **Invoiced**, with corrections taken off, and what the till took in under **Collected**. Neither is added to the figure. An invoice paid at the till is in **Collected** and not in the line.
- The current period is partial; its figures still change.
- Under a figure stands at most one line: the one that changes its meaning, for example that the period is not over or that something is left out.
- **How this is counted**, at the end of the page, opens everything else: what the figures share first, once, then each figure's own notes under its name. The PDF prints the notes with each figure.

**See also:** [The Invoicing screen](help:user.invoicing.hub)

<!-- anchor: user.invoicing.bi-classes -->
### Classes in the analytics

**Audience:** Owner · Billing administrator

You want to know how full your classes were, what they brought in and how long each teacher taught.

**Steps**

1. Open [Business analytics](app:/bi) and choose the period. **Week** shows Monday to Sunday.
2. Under **Space and capacity**, read **How full the classes were**, **Who came**, **Did not come**, **Cancelled late** and **Still waiting at the start**.
3. Under **Finance**, read **Invoiced for classes**, **Received for classes** and **Worth of the classes**.
4. Tap a figure, or **Show the rows behind it**, to see the classes, documents, payments or places it is made of. A row with an arrow opens its class. If you agreed fees with freelance teachers, **Fee of the class** stands beside the worth of a class; it is not taken off it.
5. Choose **Teacher** under **Group by** to compare teachers.
6. Under **How full the classes were**, tap **Hours given per teacher** for the hours of each teacher in the period.

<p><img src="images/user-invoicing-bi-classes--rows.en.jpg" width="280"></p>

**Good to know**

- **Worth of the classes** is what the places people used had cost. It is not a second income, and no costs are taken off.
- A teacher paid by share sees what the class was worth.
- Figures of a few customers are not shown one by one.
- The hours run from the start to the end of each class held. A class with two teachers counts its whole time for both; appointments are not counted. Names stand in alphabetical order.
- The amounts need the right to see finances; teachers and their hours need the right to see personal data.
- A file holds the figures of the period with their notes: **Export as PDF** for the page, and a saved report also as **CSV (data)** or **Workbook (XLSX)**. The rows behind a figure and the hours per teacher are read on the page and are in no file. A week cannot be exported.

**See also:** [Business analytics](help:user.invoicing.bi)

<!-- anchor: user.invoicing.bi-costs -->
### Costs, commitments and shared costs in the analytics

**Audience:** Owner · Billing administrator

You want the purchase side of the analytics: what the space spent, still owes and still expects to pay, and how shared costs fall on each resource.

**Steps**

1. Open [Business analytics](app:/bi) and choose the months.
2. Read **Operating costs (recorded)**, **Sales less recorded operating costs**, **Book depreciation (recorded)** and **Equipment bought (capitalised)**.
3. Read **Paid out (recorded)**, **Still to be billed (contracts)** and **Expected to pay (owed + contracts)** for the cash side.
4. Read **Shared costs by resource**, and tap **Allocation rules** to say how a purchase category is spread over levels and offices.
5. In a rule, choose the **Purchase category** (or **One purchase line**), the **Weights (whole numbers; empty or 0 is no share)**, the **Basis (why these weights)** and **In force from**, then save. **Stop the rule** ends it from this month on.

**Good to know**

- A rule can name a whole **site**, not only a floor, a room, a table or a seat. The site's share goes to its rooms in equal parts, to the cent; a room that also has its own weight gets both. A floor that names no site counts for the default site. To share out the rent of a building differently, for example by size, take the site off the rule and give each room its own weight.
- A site without any room keeps its share. In **The cost lines behind each amount** it stands under the site, with the rule that left it there. The rooms of a site are those on the plan today, also for earlier months.
- Figures say what they count. **Sales less recorded operating costs** is not a profit: no depreciation or payroll is in it, and only the bank charges you recorded are. **Paid out (recorded)** is recorded payments, not a reconciled bank balance. Beneath it the card says how much of it the bank confirmed: the part of those payments that imported bank lines carry, counted in the month each payment was reported, even when the bank booked it later. A payment that came back is not confirmed.
- What counts as sales there are your invoices and the sales at your till, less credit notes and corrections, all net of tax. A sale at the till counts on the day of its receipt. An invoice paid at the till counts once, as the invoice. If a receipt is in another currency, or its lines do not make up its total, the figure stays empty and the card says why. Goods you buy are costs of the month of the purchase, not of the month in which you sell them.
- **An estimate says what it is drawn from.** Behind the pace of the running month and behind the projection stands which sales are in them: **Drawn from invoices only.** or **Drawn from the invoices and the sales at the till.** The tiles of the overview say it in brackets. **Invoiced** never holds what the till sold; that stands on a line of its own beneath it.
- Depreciation is known only when your accountant's confirmed book values cover exactly the chosen months; otherwise it is unknown, never 0.
- A cost no rule spreads stays unallocated, never split evenly. The allocation is an analysis: no member is billed and no document changes.
- Each cost line is spread once, so a quarter is the sum of its months, to the cent. A purchase line that names its desk, office or level is counted there before any category rule; one that names only its site and that no rule spreads is counted on the site. **The cost lines behind each amount** opens, for each resource and site, the cost lines that make its amount, with the rule and revision that spread each one.
- Allocation rules need **Manage tariffs and billing rules**.

**See also:** [Business analytics](help:user.invoicing.bi) · [The equipment register](help:user.money.purchases.equipment)
