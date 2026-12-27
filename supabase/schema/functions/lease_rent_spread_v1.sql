-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_rent_spread_v1(p_workspace_id uuid, p_lease_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_bill record;
  v_ways jsonb;
begin
  perform public.lease_actor(p_workspace_id, false);
  if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, 'finance.cost_allocation') then
    perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to read what spreads the rent');
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    perform public.refuse('DKN01', null, 'the purchase figures are not enabled for this workspace');
  end if;
  if not exists (select 1 from public.premises_leases l where l.id = p_lease_id and l.workspace_id = p_workspace_id) then
    perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease');
  end if;

  select d.id, coalesce(d.original_date, d.received_on) as billed_on, d.category into v_bill
    from public.lease_terms t
    join public.expense_occurrences o on o.schedule_id = t.schedule_id and o.workspace_id = p_workspace_id
    join public.purchase_commitment_matches m on m.occurrence_id = o.id and m.kind in ('match', 'variance')
    join public.purchase_documents d on d.id = m.purchase_id and d.workspace_id = p_workspace_id
   where t.lease_id = p_lease_id and t.kind = 'rent' and d.state = 'approved'
     and not exists (select 1 from public.purchase_commitment_matches r where r.original_match_id = m.id)
   order by coalesce(d.original_date, d.received_on) desc, d.created_datetime desc, d.id
   limit 1;
  if v_bill.id is null then return jsonb_build_object('state', 'no_bill'); end if;

  select jsonb_agg(distinct case when s.outcome = 'rule' and s.total_weight > 0
                                 then jsonb_build_object('state', 'rule', 'rule_id', s.rule_id, 'revision', s.revision, 'basis', s.basis)
                                 else jsonb_build_object('state', case s.outcome when 'rule' then 'none' else s.outcome end) end)
    into v_ways
    from public.cost_allocation_line_shares(p_workspace_id, v_bill.billed_on, v_bill.billed_on) s
   where s.purchase_id = v_bill.id and s.line_first;
  return jsonb_build_object('billed_on', v_bill.billed_on, 'category', v_bill.category)
      || case when v_ways is null then jsonb_build_object('state', 'none')
              when jsonb_array_length(v_ways) > 1 then jsonb_build_object('state', 'mixed')
              else v_ways -> 0 end;
end;
$function$
