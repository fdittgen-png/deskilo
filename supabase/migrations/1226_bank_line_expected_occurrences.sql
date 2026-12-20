-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no table changes; bank_statement_lines_v1 patched at three anchors with one more key, which an app of the last
--  release ignores. Every call an app of the last release makes is answered as before)
--
-- #5203 PR 1 -- the expected occurrence is proposed on the debit. The rent of January is debited: the line says
-- "Rent of January, 1,000.00 expected", the person records the lessor's bill from it, and the bill is matched to that
-- month by the match the app already calls (match_purchase_commitments_v1, unchanged).
--
--   bank_statement_lines_v1 returns, for a debit still open that carries nothing (no payment, no invoice, no bill
--   recorded from it) in the space's currency, the occurrences a contract of the business expects ('expected_candidates'):
--   a lease's terms, a rented room, a contract the business pays itself (origin workspace_contract), not rejected and
--   not matched to any bill line, whose supplier the line names (the supplier's current IBAN is the line's, or the
--   line's counterparty is the supplier's name, folded), and whose due day lies within bank.match_window_days of the
--   line's value day. Each says how the supplier was named ('named_by': iban or name) and how its amount fits
--   ('fit'): 'exact' alone the debit's amount; 'sum' with another of the same supplier ('partner') the debit's amount;
--   'differs' with 'difference_cents' the debit's amount less the expected one. Exact ones first, then sums, then
--   the others, each by the smallest difference and the nearest due day. Returned only to a person who holds
--   managePurchases, under the gate of match_purchase_commitments_v1 (purchases, and premisesLease, externalRooms or
--   scheduledExpenses); to anyone else the list is empty.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the lines: what a contract expects a debit to be ───────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_ws uuid;
begin
$o$,
    $n$  v_ws uuid;
  v_expects boolean;
begin
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  return coalesce((
    select jsonb_agg(jsonb_build_object(
$o$,
    $n$  -- #5203: what a contract expects, for the person who may match a bill to it, under the match's own gate.
  v_expects := public.has_permission(v_ws, 'managePurchases')
    and public.feature_effective(v_ws, 'purchases')
    and (public.feature_effective(v_ws, 'premisesLease') or public.feature_effective(v_ws, 'externalRooms')
         or public.feature_effective(v_ws, 'scheduledExpenses'));
  return coalesce((
    select jsonb_agg(jsonb_build_object(
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$        else '[]'::jsonb end)
      order by l.position)
$o$,
    $n$        else '[]'::jsonb end,
      -- #5203: the occurrences a contract expects that an open debit which carries nothing could be: of a supplier
      -- the line names by its IBAN or its name, due within the matching window, matched to no bill yet. The debit's
      -- amount alone first, then summed with another of the same supplier, then the others with their difference.
      'expected_candidates', case
        when v_expects and l.amount_cents < 0 and l.state = 'open' and l.invoice_id is null
             and l.outgoing_payment_id is null
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id)
             and not exists (select 1 from public.purchase_documents pd
                              where pd.workspace_id = l.workspace_id and pd.source_bank_line_id = l.id
                                and pd.state not in ('rejected', 'cancelled')) then
          coalesce((
            with c as (
              select o.id, o.due_on, o.amount_cents::bigint as amount_cents, s.supplier_id, su.name as supplier,
                     t.kind as term_kind, coalesce(nullif(t.label, ''), s.title) as label,
                     case when exists (select 1 from public.supplier_bank_revisions br
                                        where br.supplier_id = su.id and br.revision = su.bank_revision
                                          and br.iban <> '' and br.iban = l.counterparty_iban)
                          then 'iban' else 'name' end as named_by
                from public.expense_occurrences o
                join public.expense_schedules s on s.id = o.schedule_id and s.workspace_id = o.workspace_id
                join public.suppliers su on su.id = s.supplier_id and su.workspace_id = s.workspace_id
                left join public.lease_terms t on t.schedule_id = o.schedule_id
               where o.workspace_id = l.workspace_id and s.origin = 'workspace_contract' and o.status <> 'rejected'
                 and abs(o.due_on - l.value_date)
                     <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
                 and coalesce((select sum(x.allocated_cents) from public.purchase_commitment_matches x
                                where x.occurrence_id = o.id), 0) = 0
                 and (exists (select 1 from public.supplier_bank_revisions br
                               where br.supplier_id = su.id and br.revision = su.bank_revision
                                 and br.iban <> '' and br.iban = l.counterparty_iban)
                      or (btrim(coalesce(l.counterparty_name, '')) <> ''
                          and public.template_search_fold(btrim(l.counterparty_name))
                              = public.template_search_fold(btrim(su.name))))
            ), f as (
              select c.*, p.id as partner_id, p.due_on as partner_due_on, p.amount_cents as partner_cents,
                     p.term_kind as partner_kind, p.label as partner_label,
                     case when c.amount_cents = -l.amount_cents then 0 when p.id is not null then 1 else 2 end as rank
                from c
                left join lateral (
                  select c2.* from c c2
                   where c2.id <> c.id and c2.supplier_id = c.supplier_id and c.amount_cents <> -l.amount_cents
                     and c.amount_cents + c2.amount_cents = -l.amount_cents
                   order by abs(c2.due_on - c.due_on), c2.id
                   limit 1) p on true
            )
            select jsonb_agg(jsonb_build_object(
                     'occurrence_id', f.id, 'due_on', f.due_on, 'amount_cents', f.amount_cents,
                     'supplier_id', f.supplier_id, 'supplier', f.supplier,
                     'term_kind', f.term_kind, 'label', f.label, 'named_by', f.named_by,
                     'fit', case f.rank when 0 then 'exact' when 1 then 'sum' else 'differs' end,
                     'difference_cents', -l.amount_cents - f.amount_cents,
                     'partner', case when f.partner_id is not null then
                        jsonb_build_object('occurrence_id', f.partner_id, 'due_on', f.partner_due_on,
                                           'amount_cents', f.partner_cents, 'term_kind', f.partner_kind,
                                           'label', f.partner_label) end)
                     order by f.rank, abs(-l.amount_cents - f.amount_cents), abs(f.due_on - l.value_date), f.id)
              from f), '[]'::jsonb)
        else '[]'::jsonb end)
      order by l.position)
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1226);
