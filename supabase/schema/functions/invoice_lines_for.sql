-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_lines_for(p_member_id uuid, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_stmt jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_row record;
  v_workspace uuid;
  v_default numeric;
  v_tariff numeric;
  v_acc record;
  -- #985 — the date whose rate this month's supplies carry.
  v_tax_point date;
begin
  v_stmt := public.member_statement(p_member_id, p_period);
  select workspace_id into v_workspace from public.members where id = p_member_id;
  -- The workspace's day, the tax point create_invoice takes for the same period: on the database's day (UTC) a
  -- workspace far from UTC showed, near midnight, the rate of another day than the one its invoice is taxed on.
  v_tax_point := public.workspace_vat_tax_point(v_workspace, p_period);
  v_default := public.workspace_default_vat_percent(v_workspace, v_tax_point);
  v_tariff := public.workspace_tariff_vat_percent(v_workspace, v_tax_point);

  if (v_stmt->>'fee_cents')::int > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'subscription',
      'label', v_stmt->>'subscription_pct',
      'quantity', 1,
      'vat_percent', v_tariff,
      'amount_cents', (v_stmt->>'fee_cents')::int);
  end if;
  if (v_stmt->>'overage_cents')::int > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'overage',
      'label', '',
      'quantity', (v_stmt->>'extra_half_days')::int,
      'vat_percent', v_tariff,
      'amount_cents', (v_stmt->>'overage_cents')::int);
  end if;
  if jsonb_typeof(v_stmt->'accessory_supplement_by_rate') = 'array' then
    for v_acc in
      select (e.value->>'percent')::numeric as percent,
             (e.value->>'cents')::int as cents
        from jsonb_array_elements(v_stmt->'accessory_supplement_by_rate') e
    loop
      if v_acc.cents > 0 then
        v_lines := v_lines || jsonb_build_object(
          'kind', 'accessories', 'label', '', 'quantity', 1,
          'vat_percent', v_acc.percent,
          'amount_cents', v_acc.cents);
      end if;
    end loop;
  elsif coalesce((v_stmt->>'accessory_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'accessories', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'accessory_supplement_cents')::int);
  end if;
  if coalesce((v_stmt->>'level_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'level', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'level_supplement_cents')::int);
  end if;
  if coalesce((v_stmt->>'office_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'office', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'office_supplement_cents')::int);
  end if;
  if coalesce((v_stmt->>'desk_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'desk', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'desk_supplement_cents')::int);
  end if;

  for v_row in
    select kind, category, description, text_facts,
           (select rc.id from public.reservation_charges rc where rc.ledger_charge_id = le.id limit 1) as rental_charge,
           (amount_cents - case when le.kind = 'credit' and le.category = 'expense'
                                then public.purchase_credit_paid(le.id) else 0 end
                     - case when le.kind = 'credit'
                            then public.payment_used_cents(le.id) else 0 end)::int
             as amount_cents,
           vat_percent, supply_class,
           -- what the charge sells: by the service it names, as that service is now; null where nothing says it
           case when le.kind <> 'charge' then null
                when le.category = 'package' then 'service'
                when le.category = 'service' and le.event_id is null and le.occurred_on is not null then 'service'
                when le.category = 'service' then
                  (select case when s.stockable then 'goods' else 'service' end
                     from public.events e
                     join public.services s on s.id::text = e.payload ->> 'service_id' and s.workspace_id = e.workspace_id
                    where e.id = le.event_id)
           end as sells
      from public.ledger_entries le
     where le.member_id = p_member_id
       and le.period = p_period
       and (le.kind <> 'credit' or le.allocation_mode = 'legacy')
       -- the credit of a match that waits for its approval pays nothing yet
       and (le.kind <> 'credit' or not public.match_credit_waits(le.id))
       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
       and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
       and not exists (select 1 from public.ledger_credit_moves mv
                        where le.id in (mv.from_credit_id, mv.reversal_ledger_id))
       and ((le.kind = 'charge'
             and le.category in ('service', 'package', 'adjustment'))
         or (le.kind = 'credit'
             and le.category in ('payment', 'expense', 'adjustment')))
     order by le.created_at
  loop
    -- #2574: a claim paid in cash states only what is left of its credit.
    if v_row.amount_cents <= 0 then continue; end if;
    v_lines := v_lines || (jsonb_build_object(
      'kind', v_row.category,
      'supply', v_row.supply_class,
      'label', v_row.description,
      'quantity', 1,
      -- The rate stamped when the charge was booked; else the default
      -- at the period's tax point. A credit is money moving: no VAT.
      'vat_percent', case when v_row.kind = 'credit'
                          then coalesce(v_row.vat_percent, 0)
                          else coalesce(v_row.vat_percent, v_default) end,
      'amount_cents', case when v_row.kind = 'credit'
                           then -v_row.amount_cents
                           else v_row.amount_cents end)
      -- #3809: the description as facts, frozen into the signed line.
      || case when v_row.text_facts is null then '{}'::jsonb
              else jsonb_build_object('text', v_row.text_facts) end
      || case when v_row.rental_charge is null then '{}'::jsonb
              else jsonb_build_object('reservation_charge_id', v_row.rental_charge) end
      || case when v_row.sells is null then '{}'::jsonb else jsonb_build_object('sells', v_row.sells) end);
  end loop;

  return v_lines;
end;
$function$

CREATE OR REPLACE FUNCTION public.invoice_lines_for(p_member_id uuid, p_period text, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_all jsonb;
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
begin
  v_all := public.invoice_lines_for(p_member_id, p_period);
  for v_line in select * from jsonb_array_elements(v_all) loop
    if p_kind = 'full' then
      v_out := v_out || v_line;
    elsif p_kind = 'subscription' and v_line->>'kind' = 'subscription' then
      v_out := v_out || v_line;
    elsif p_kind = 'usage' and v_line->>'kind' is distinct from 'subscription' then
      v_out := v_out || v_line;
    end if;
  end loop;
  -- Credits alone make no document: they stay on the account, for a reimbursement or another invoice.
  if not exists (select 1 from jsonb_array_elements(v_out) l where (l ->> 'amount_cents')::int > 0) then
    return '[]'::jsonb;
  end if;
  return v_out;
end;
$function$
