-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_expense_repartition(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_r public.expense_repartitions; v_share jsonb; v_bill text;
begin
  select * into v_r from public.expense_repartitions where id = p_id for update;
  if v_r.id is null or v_r.applied_at is not null then return; end if;
  -- a bill being made is waited for: a share stands on it or on the next
  perform pg_advisory_xact_lock(hashtext(v_r.workspace_id::text));
  for v_share in select * from jsonb_array_elements(v_r.shares) loop
    -- a share that is given back is a credit on the account and needs no bill
    v_bill := case when v_r.amount_cents > 0 then public.member_open_charge_period((v_share->>'member_id')::uuid, v_r.period)
                   else v_r.period end;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent)
    values
      (v_r.workspace_id,
       (v_share->>'member_id')::uuid,
       case when v_r.amount_cents > 0 then 'charge' else 'credit' end,
       'adjustment',
       abs((v_share->>'amount_cents')::int),
       -- a shared cost has a month and no day
       v_r.title || case when v_bill <> v_r.period then ' · ' || v_r.period else '' end,
       v_bill,
       v_r.event_id,
       public.workspace_default_vat_percent(v_r.workspace_id));
  end loop;
  update public.expense_repartitions
     set applied_at = public.business_now(v_r.workspace_id), status = 'confirmed',
         decided_at = coalesce(decided_at, public.business_now(v_r.workspace_id))
   where id = p_id;
end;
$function$
