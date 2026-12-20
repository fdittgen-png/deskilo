-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (kpi_purchases_summary patched at three anchors with one more key, its parameters unchanged. An app of the last
--  release reads the summary as before and does not read the new key)
--
-- #5294 (#5206 PR 3, over the legs of #5202) -- beside the payments recorded as made, what the bank confirmed of them.
-- kpi_purchases_summary answers outflows_confirmed_minor: of the payments out it counts in outflows_minor (reported or
-- reconciled, by the day they were reported paid), the part that imported bank lines evidence, read over the legs that
-- tie lines to payments. A line's first payment (bank_statement_lines.outgoing_payment_id) is evidenced for what the
-- line holds beyond its further payments, each further payment (bank_line_payments) for its own amount, and a payment
-- never for more than its amount. So one payment is confirmed by two lines, and a line confirms a payment in part.
--
-- Date basis: the month the payment was reported paid, the date basis of outflows_minor, so the two figures of a month
-- speak of the same payments. 500.00 reported on 31 Dec and booked by the bank on 2 Jan is confirmed in December.
-- A payment that came back (return_bank_line_out_v1, 1220) is unlinked from its line: nothing confirms it any more.
-- Read now: a line reconciled after the period confirms the period's payment. No refusal changes.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.kpi_purchases_summary(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_ap bigint; v_member bigint; v_out bigint; v_outs int;
$o$,
    $n$  v_ap bigint; v_member bigint; v_out bigint; v_outs int; v_confirmed bigint;
$n$);
  if v_def is null then raise exception 'kpi_purchases_summary: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  select count(*), coalesce(sum(l.gross), 0)
    into v_pending, v_pending_minor
$o$,
    $n$  -- What the bank confirmed of the same payments, over the legs that tie bank lines to payments: a line's first
  -- payment for what the line holds beyond its further payments, each further payment for its own amount, never
  -- more than the payment. In the month the payment was reported, whatever day the bank booked it.
  with paid as (
    select p.id, p.amount_cents
      from public.outgoing_payments p
     where p.workspace_id = p_workspace_id and p.state in ('reported', 'reconciled')
       and p.reported_paid_on between v_start and v_cut
  ), legs as (
    select l.outgoing_payment_id as payment_id,
           greatest(-l.amount_cents::bigint - coalesce((select sum(b.amount_cents) from public.bank_line_payments b
                                                         where b.line_id = l.id), 0), 0)::bigint as cents
      from public.bank_statement_lines l
      join paid on paid.id = l.outgoing_payment_id
     where l.workspace_id = p_workspace_id and l.amount_cents < 0
    union all
    select b.outgoing_payment_id, b.amount_cents::bigint
      from public.bank_line_payments b
      join paid on paid.id = b.outgoing_payment_id
     where b.workspace_id = p_workspace_id
  )
  select coalesce(sum(least(paid.amount_cents::bigint, c.cents)), 0)::bigint
    into v_confirmed
    from paid
    join (select payment_id, sum(cents)::bigint as cents from legs group by 1) c on c.payment_id = paid.id;

  select count(*), coalesce(sum(l.gross), 0)
    into v_pending, v_pending_minor
$n$);
  if v_def is null then raise exception 'kpi_purchases_summary: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'outflows', v_outs,
$o$,
    $n$    'outflows', v_outs,
    'outflows_confirmed_minor', v_confirmed::text,
$n$);
  if v_def is null then raise exception 'kpi_purchases_summary: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.kpi_purchases_summary(uuid, text, text) from public, anon;
grant execute on function public.kpi_purchases_summary(uuid, text, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1225);
