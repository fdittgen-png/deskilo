-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two reads answer more keys, their parameters and grants are unchanged and every key they had keeps its meaning. An app of
--  the last release ignores the new ones: it tells a credit note by its amount and shows no rest of it, as before.)
--
-- A person's own finances tell a credit note of zero from an invoice of zero, and say how much of a credit note is still to
-- be paid back.
--
-- 1. What a document is.
-- Goods given back together with the line that took their deposit off can cancel out: such a credit note has a total of
-- zero, and its amount no longer says what it is. my_finance_overview_v2 and my_financial_activity_v2 answer for every
-- document whether it credits an invoice (`credits_invoice`). The app decides with the amount, by the rule the documents of
-- the business follow. A payment and a usage are no documents and answer null.
--
-- The answer is a yes or a no and not the id of the credited invoice: the table only holds that both documents are of one
-- business. That they are of one person is kept by the functions that write a credit note, not by the table.
--
-- 2. What is still to be paid back.
-- still_due_cents is what a payment may settle and never goes below zero, so it is 0 on every credit note.
-- my_finance_overview_v2 answers `refund_due_cents` for a credit note, by the one rule the refund itself follows
-- (credit_note_refund_due_cents): what was paid back and what waits for its approval is off, and one that only lowered an
-- unpaid invoice, or comes to zero, answers 0. Every other document answers null.
-- A first refund of a part gives a credit note the state 'refunded', and the settled documents are cut at the newest 300.
-- One with a rest is therefore answered with the documents still open, whatever its age.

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
  -- Asked for credit notes only: the rule reads the invoice and its other credit notes. What a credit note is, the app and
  -- this line tell alike: below zero, or zero and crediting an invoice.
  v_def := pg_temp.place_replace(v_def,
    $p$public\.invoice_still_due_cents\(i\.id\)\s+as\s+still_due_cents\s*,$p$,
    $n$public.invoice_still_due_cents(i.id) as still_due_cents,
           case when i.total_cents < 0 or (i.total_cents = 0 and i.credit_of_invoice_id is not null)
                then public.credit_note_refund_due_cents(i.id) end as refund_due_cents,$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$'still_due_cents'\s*,\s*a\.still_due_cents\s*,$p$,
    $n$'still_due_cents', a.still_due_cents, 'refund_due_cents', a.refund_due_cents,$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$from\s+mine\s+where\s+state\s+in\s*\('open',\s*'awaiting_validation',\s*'partially_paid'\)$p$,
    $n$from mine where state in ('open', 'awaiting_validation', 'partially_paid') or refund_due_cents > 0$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$from\s+mine\s+where\s+state\s+not\s+in\s*\('open',\s*'awaiting_validation',\s*'partially_paid'\)$p$,
    $n$from mine where state not in ('open', 'awaiting_validation', 'partially_paid') and coalesce(refund_due_cents, 0) = 0$n$);
  if v_def is null then
    raise exception '1419: a place of my_finance_overview_v2 is not found exactly once' using errcode = 'P0001';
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
    raise exception '1419: a place of my_financial_activity_v2 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1419);
