-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_dunning_state_core(p_invoice_id uuid, p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_mat public.invoice_maturities;
  v_bal record;
  v_rules jsonb;
  v_tz text;
  v_levels int;
  v_between int;
  v_today date;
  v_foreign int;
  v_collectible int;
  v_count int;
  v_last timestamptz;
  v_hold text;
  v_level int;
  v_phase text;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKN04'; end if;
  select * into v_mat from public.invoice_maturities where invoice_id = p_invoice_id;
  select * into v_bal from public.invoice_balance(p_invoice_id);
  select coalesce(w.dunning_rules, '{}'::jsonb), coalesce(nullif(w.timezone, ''), 'UTC')
    into v_rules, v_tz from public.workspaces w where w.id = v_inv.workspace_id;
  v_levels := least(greatest(coalesce((v_rules ->> 'levels')::int, 3), 1), 9);
  v_between := least(greatest(coalesce((v_rules ->> 'between_days')::int, 14), 1), 365);
  v_today := (p_at at time zone v_tz)::date;

  -- a credit note in another currency lowers nothing here: a person looks at it first
  select count(*) into v_foreign from public.invoices c
   where c.workspace_id = v_inv.workspace_id and c.credit_of_invoice_id = v_inv.id and c.currency <> v_inv.currency
     and c.total_cents < 0 and c.voided_at is null and c.settled_by_invoice_id is null;

  -- what no confirmed payment has paid and nobody gave up: a payment that waits is in it, and holds the reminder below
  v_collectible := case when v_inv.voided_at is not null or v_inv.settled_by_invoice_id is not null then 0
                        else greatest(v_bal.total - v_bal.paid - v_bal.given_up, 0) end;

  select count(*), max(sent_at) into v_count, v_last
    from public.invoice_reminders r where r.invoice_id = p_invoice_id;

  select h.reason into v_hold from public.invoice_dunning_holds h
   where h.invoice_id = p_invoice_id and h.released_at is null;
  v_hold := coalesce(v_hold,
              case when v_foreign > 0 then 'mixed_currency'
                   when v_bal.waiting > 0 then 'pending_payment' end);

  v_phase := case
    when v_collectible = 0 then 'settled'
    when v_mat.due_on is null then 'unknown_maturity'
    when v_today < v_mat.due_on then 'pre_due'
    when v_today = v_mat.due_on then 'due_today'
    else 'overdue' end;

  -- All that stands between the customer and the business in this currency, every invoice and every credit: while it is in the
  -- customer's favour, nobody asks them for one of the invoices. Read only where a reminder could follow.
  if v_phase = 'overdue' and v_hold is null and coalesce((
       select sum(x.amount_cents)
         from public.customer_statement_items(v_inv.workspace_id, v_inv.member_id, p_at + interval '1 microsecond') x
        where x.currency = v_inv.currency), 0) < 0 then
    v_hold := 'in_credit';
  end if;

  v_level := case
    when v_phase <> 'overdue' or v_hold is not null or v_count >= v_levels then null
    when v_count = 0 then 1
    when v_today >= ((v_last at time zone v_tz)::date + v_between) then v_count + 1
    else null end;

  return jsonb_build_object(
    'invoice_id', v_inv.id,
    'currency', v_inv.currency,
    'total_cents', v_inv.total_cents,
    'confirmed_cents', v_bal.paid,
    'credited_cents', v_bal.credited,
    'pending_cents', v_bal.waiting,
    'written_off', exists (select 1 from public.invoice_matches m
                            where m.invoice_id = p_invoice_id and m.status = 'confirmed' and m.writeoff_at is not null),
    'collectible_cents', v_collectible,
    'due_on', v_mat.due_on,
    'maturity_basis', coalesce(v_mat.basis, 'unknown'),
    'maturity_evidence', v_mat.evidence,
    'phase', v_phase,
    'hold', v_hold,
    'reminders_sent', v_count,
    'levels', v_levels,
    'level_due', v_level,
    'days_overdue', case when v_phase = 'overdue' then v_today - v_mat.due_on end,
    'automatic_allowed', v_level is not null and v_mat.basis = 'document_term');
end $function$
