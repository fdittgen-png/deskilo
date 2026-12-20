-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (invoice_lines_for(uuid, text) restated whole, its parameters and its answer's shape unchanged; an app of the last
--  release reads the same lines, whose rate is now the one in force on the workspace's day)
--
-- The lines of a member's invoice pick their rate on the workspace's day, the same day create_invoice taxes on.
--
-- invoice_lines_for chose the rate of the subscription, the overage, the supplements and every charge booked without
-- a rate at vat_tax_point(period): the least of the period's last day and the database's day (UTC). create_invoice
-- already takes the period's tax point on the workspace's day (workspace_vat_tax_point, 1223). Near midnight a
-- workspace far from UTC showed line rates of another day than the one its invoice is taxed on: a version beginning
-- on the workspace's day was missed east of UTC, one beginning on its next day was taken west of it. The function
-- now reads workspace_vat_tax_point(workspace, period); its three-argument form splits what it answers and follows.
--
-- invoice_lines_for has taken five anchored patches since its last whole definition (0182), past the ceiling of
-- two: it is restated whole from its snapshot (supabase/schema/functions, pg_get_functiondef of the replayed
-- schema), which carries 0403's supply, 0467's reimbursements, 0688's moved credits, 0738's text facts and 0901's
-- legacy credits. Against that body the change is the tax point line alone.

-- restates 0182: 3 of 122 lines change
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
           (amount_cents - case when le.kind = 'credit' and le.category = 'expense'
                                then public.purchase_credit_paid(le.id) else 0 end
                     - case when le.kind = 'credit'
                            then public.payment_used_cents(le.id) else 0 end)::int
             as amount_cents,
           vat_percent, supply_class
      from public.ledger_entries le
     where le.member_id = p_member_id
       and le.period = p_period
       and (le.kind <> 'credit' or le.allocation_mode = 'legacy')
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
              else jsonb_build_object('text', v_row.text_facts) end);
  end loop;

  return v_lines;
end;
$function$;

revoke execute on function public.invoice_lines_for(uuid, text) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1235);
