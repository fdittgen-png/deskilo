-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- What the tax reference says of France: a sentence of its own for an association from a day that is still to come when the
-- file is written, the article for public bodies as before, examples and the name of the usual rate, and ten years for a
-- voucher and for an invoice. Every other country, and every invoice and business, is left alone.
begin;
select plan(14);

-- The text of the exemption sentence [p_key] of France in force on [p_on]; null where there is none.
create function pg_temp.sentence(p_key text, p_on date) returns text language sql as $fn$
  select t.value ->> 'text' from public.tax_reference t
   where t.domain = 'exemption_text' and t.country = 'FR' and t.key = p_key
     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
$fn$;

select is(pg_temp.sentence('not_subject_association', date '2027-01-15'), 'Exonération de TVA, art. 261, 7-1° du CGI',
  'an association has a sentence of its own');
select is(pg_temp.sentence('not_subject_association', date '2027-01-14'), null,
  'an invoice issued before that day finds no such sentence, and keeps the one it was printed with');
select is(pg_temp.sentence('not_subject', date '2026-06-01'), 'TVA non applicable — opération hors champ (art. 256 B du CGI).',
  'the sentence invoices were printed with stands');
select is(pg_temp.sentence('not_subject', date '2027-06-01'), 'TVA non applicable — opération hors champ (art. 256 B du CGI).',
  'and a public body goes on with it');
select is(pg_temp.sentence('exempt', date '2027-06-01'), 'TVA non applicable, art. 293 B du CGI',
  'the small-business scheme has its article');

select is((select array_agg(t.key order by t.key collate "C") from public.tax_reference t
            where t.country = 'FR' and t.domain in ('exemption_text', 'group_example') and t.value ->> 'text' like '%293 B%'),
  array['exempt'], 'no other row names the article of the small-business scheme');
select is((select t.value ->> 'text' from public.tax_reference t
            where t.country = 'FR' and t.domain = 'group_example' and t.key = 'standard'),
  'Prestations, boissons alcoolisées', 'the usual rate names no drink of another rate');
select is((select t.value ->> 'text' from public.tax_reference t
            where t.country = 'FR' and t.domain = 'group_example' and t.key = 'not_subject'),
  'Association à but non lucratif (art. 261, 7-1° du CGI)', 'the example of a business without VAT names the article of associations');
select results_eq($q$select t.value ->> 'label', (t.value ->> 'percent')::numeric, t.valid_from from public.tax_reference t
                      where t.country = 'FR' and t.domain = 'rate' and t.key = 'standard'$q$,
  $q$values ('Taux normal 20 %'::text, 20::numeric, date '1900-01-01')$q$, 'the usual rate has its French name, and is no new rate');

select is((public.retention_rule_of('FR', 'voucher') ->> 'years')::int, 10, 'a voucher is kept ten years');
select is((public.retention_rule_of('FR', 'invoice') ->> 'years')::int, 10, 'and an invoice as long');
select is((public.retention_rule_of('FR', 'correspondence') ->> 'years')::int, 6, 'letters are not touched');
select is((select count(*)::int from public.tax_reference t
            where t.country = 'FR' and t.domain = 'retention' and t.key in ('voucher', 'invoice')
              and t.source like '%10 years%' and not t.confirmed), 2, 'the source says the same years, and waits for an accountant');
select is((public.retention_rule_of('DE', 'voucher') ->> 'years')::int, 8, 'another country keeps its own');

select * from finish();
rollback;
