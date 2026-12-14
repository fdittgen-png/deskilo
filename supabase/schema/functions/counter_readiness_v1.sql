-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_readiness_v1(p_workspace_id uuid, p_till_id uuid DEFAULT NULL::uuid, p_release text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_regime text;
  v_ops jsonb := '[]'::jsonb;
  v_ready boolean := true;
  o public.counter_country_operations;
  m public.counter_mandatory_operations;
  v_eff text;
  v_why text;
  v_mandatory boolean;
  v_release text := nullif(btrim(coalesce(p_release, '')), '');
  v_comm jsonb;
  v_outages jsonb;
  v_tills jsonb := '[]'::jsonb;
  v_details boolean;
  v_ops_ready boolean;
begin
  if public.mcp_is_delegated() or auth.uid() is null
     or not (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'viewFinances')) then
    perform public.refuse('DKN01', null, 'not allowed to read the counter readiness');
  end if;
  if not public.feature_effective(p_workspace_id, 'counterReceipts') then
    perform public.refuse('DKG01', null, 'counter receipts are off in this business');
  end if;
  if p_till_id is not null and not exists (select 1 from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id) then
    perform public.refuse('DKL12', '{"reason": "till_unknown"}'::jsonb, 'not a till of this business');
  end if;
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  for o in select * from public.counter_country_operations x
            where x.country_code = v_country and x.regime = v_regime
            order by array_position(array['issue_receipt', 'correct_receipt', 'reconcile_tender', 'sign_fiscal', 'export_fiscal', 'settle_invoice'], x.operation) loop
    v_eff := case when o.outcome = 'supported' and o.adapter = any (public.counter_adapters())
                       and public.counter_adapter_on(p_workspace_id, o.adapter) then 'supported' else 'unavailable' end;
    v_why := case when o.outcome <> 'supported' then 'unavailable'
                  when not (o.adapter = any (public.counter_adapters())) then 'adapter_missing'
                  when v_eff = 'unavailable' then 'adapter_off' else '' end;
    select * into m from public.counter_mandatory_operations y
     where y.country_code in ('*', v_country) and y.regime = v_regime and y.operation = o.operation
     order by y.country_code = '*' limit 1;
    -- mandatory: always, or wherever the registry offers it
    v_mandatory := m.operation is not null and (m.applies = 'always' or o.outcome = 'supported');
    v_ops := v_ops || jsonb_build_array(jsonb_build_object(
      'operation', o.operation, 'outcome', v_eff, 'registry_outcome', o.outcome, 'reason', v_why, 'note', o.reason,
      'specification', o.specification, 'specification_version', o.specification_version, 'effective_from', o.effective_from,
      'adapter', o.adapter, 'confirmed', o.confirmed, 'mandatory', v_mandatory));
    if v_mandatory and v_eff <> 'supported' then
      v_ready := false;
    end if;
  end loop;
  -- a mandatory operation the registry has no row for: not ready, and said so
  for m in select distinct on (y.operation) * from public.counter_mandatory_operations y
            where y.country_code in ('*', v_country) and y.regime = v_regime
              and not exists (select 1 from public.counter_country_operations x
                               where x.country_code = v_country and x.regime = v_regime and x.operation = y.operation)
            order by y.operation, y.country_code = '*' loop
    v_ops := v_ops || jsonb_build_array(jsonb_build_object('operation', m.operation, 'outcome', 'unavailable', 'reason', 'no_row',
      'note', '', 'confirmed', false, 'mandatory', true));
    v_ready := false;
  end loop;
  v_ops_ready := v_ready;
  v_comm := public.counter_commissioning_state(p_workspace_id, p_till_id, v_release);
  if v_comm ->> 'state' = 'not_commissioned' then
    v_ready := false;
  end if;
  v_outages := case when public.counter_tse_required(p_workspace_id) then public.counter_tse_outage_state(p_workspace_id, p_till_id)
                    else '[]'::jsonb end;
  if p_till_id is not null and exists (select 1 from jsonb_array_elements(v_outages) x where (x ->> 'blocked')::boolean) then
    v_ready := false;
  end if;
  -- the details (evidence references, the exemption's basis, an outage's reason) are for the owner and who manages the
  -- sites; a cashier reads the state, the dates and the missing kinds only
  v_details := public.is_owner_of(p_workspace_id) or public.has_permission(p_workspace_id, 'manageSites');
  if not v_details then
    v_comm := v_comm - 'evidence' - 'exemption_basis';
    select coalesce(jsonb_agg(x.e - 'reason' order by x.n), '[]'::jsonb) into v_outages
      from jsonb_array_elements(v_outages) with ordinality x(e, n);
  end if;
  -- named no till: each active till with what it still misses of its own
  if p_till_id is null then
    select coalesce(jsonb_agg(jsonb_build_object('till_id', t.id, 'name', t.name, 'state', c.s ->> 'state',
             'missing', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(c.s -> 'missing') x where x ->> 'scope' = 'till'))
             order by lower(t.name)), '[]'::jsonb)
      into v_tills
      from public.counter_tills t
      cross join lateral (select public.counter_commissioning_state(p_workspace_id, t.id, v_release) as s) c
     where t.workspace_id = p_workspace_id and t.active;
  end if;
  return jsonb_build_object('country', v_country, 'fiscal_obligation', v_regime, 'ready', v_ready, 'operations', v_ops,
    'commissioning', v_comm, 'outages', v_outages, 'tills', v_tills, 'owner', public.is_owner_of(p_workspace_id), 'details', v_details,
    'operations_ready', v_ops_ready, 'mode', public.counter_commissioning_mode(p_workspace_id),
    'outage_cutoff_hours', (public.setting_value(p_workspace_id, 'counter.tse_outage_cutoff_hours') #>> '{}')::int);
end;
$function$
