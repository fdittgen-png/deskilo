-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The remainder of an appointment names its deposit as the deposit line did (1245): by the arrhes word where the
-- country says the deposit is arrhes (France: "Solde : Massage (arrhes facturées n° F-1)", and each language's arrhes
-- word), by each language's ordinary word elsewhere, as before. A call without the country's answer keeps the ordinary
-- word. The whole issued remainder of a French studio is proved by 784. Rolled back.
begin;
select plan(5);

select is(public.remainder_line_label('Massage', 'F-1', 'fr', true), 'Solde : Massage (arrhes facturées n° F-1)',
          'where the deposit is arrhes, the French remainder names the arrhes invoice');
select is(public.remainder_line_label(' Massage ', 'F-1', 'de_DE', true) || '|'
            || public.remainder_line_label('Massage', 'F-1', null, true),
          'Restbetrag: Massage (Arrhes-Rechnung Nr. F-1)|Balance: Massage (arrhes invoice no. F-1)',
          'and each language its own arrhes word, English when the language is unknown');
select is(public.remainder_line_label('Massage', 'F-1', 'fr', false), 'Solde : Massage (acompte facturé n° F-1)',
          'elsewhere the French remainder keeps the ordinary word');
select is(public.remainder_line_label('Massage', 'F-1', 'es', false) || '|'
            || public.remainder_line_label('Massage', 'F-1', 'en', false),
          'Saldo: Massage (factura de anticipo n.º F-1)|Balance: Massage (deposit invoice no. F-1)',
          'and each language its ordinary word');
select is(public.remainder_line_label('Massage', 'F-1', 'fr'), 'Solde : Massage (acompte facturé n° F-1)',
          'a call that does not say whether the deposit is arrhes keeps the ordinary word');

select * from finish();
rollback;
