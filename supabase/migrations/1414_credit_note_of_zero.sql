-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two reads answer one more key, their parameters and grants are unchanged. An app of the last release ignores the key and
--  tells a credit note by its amount as before.)
--
-- A person's own finances tell a credit note of zero from an invoice of zero.
--
-- Goods given back together with the line that took their deposit off can cancel out: such a credit note has a total of
-- zero, and its amount no longer says what it is. my_finance_overview_v2 and my_financial_activity_v2 answer for every
-- document whether it credits an invoice (`credits_invoice`). The app decides with the amount, by the rule the documents of
-- the business follow. A payment and a usage are no documents and answer null.
--
-- The answer is a yes or a no and not the id of the credited invoice: the table only holds that both documents are of one
-- business. That they are of one person is kept by the functions that write a credit note, not by the table.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text := pg_get_functiondef('public.my_finance_overview_v2()'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$i\.member_id\s+as\s+financial_subject_id\s*,$p$,
    $n$i.member_id as financial_subject_id, i.credit_of_invoice_id is not null as credits_invoice,$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$'financial_subject_id'\s*,\s*a\.financial_subject_id\s*,$p$,
    $n$'financial_subject_id', a.financial_subject_id, 'credits_invoice', a.credits_invoice,$n$);
  if v_def is null then
    raise exception '1414: a place of my_finance_overview_v2 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The four lists of one union: each names the new column, in the same place.
do $patch$
declare
  v_def text := pg_get_functiondef('public.my_financial_activity_v2(text, timestamptz, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$i\.member_id\s+as\s+financial_subject_id\s+from\s+public\.invoices$p$,
    $n$i.member_id as financial_subject_id, i.credit_of_invoice_id is not null as credits_invoice
      from public.invoices$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$l\.member_id\s+from\s+public\.ledger_entries$p$,
    $n$l.member_id,null::boolean
      from public.ledger_entries$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$p\.member_id\s+from\s+public\.payment_intents$p$,
    $n$p.member_id,null::boolean
      from public.payment_intents$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$u\.member_id\s+from\s+public\.usage_records$p$,
    $n$u.member_id,null::boolean
      from public.usage_records$n$);
  if v_def is null then
    raise exception '1414: a place of my_financial_activity_v2 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1414);
