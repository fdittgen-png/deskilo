-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_commissioning_state(p_workspace_id uuid, p_till_id uuid, p_release text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_regime text;
  v_tse boolean;
  v_conn public.counter_tse_connections;
  v_missing jsonb := '[]'::jsonb;
  v_evidence jsonb := '[]'::jsonb;
  v_ex public.counter_exemptions;
  v_lapsed timestamptz;
  v_today date;
  v_site uuid;
  v_required boolean;
  v_why text;
  k public.counter_evidence_kinds;
  e public.counter_evidence;
begin
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  v_tse := public.counter_tse_required(p_workspace_id);
  v_today := public.workspace_today(p_workspace_id);
  if p_till_id is not null then
    select t.site_id into v_site from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id;
  end if;
  if v_tse then
    select * into v_conn from public.counter_tse_connections c where c.workspace_id = p_workspace_id;
    if v_conn.workspace_id is null then
      v_missing := v_missing || jsonb_build_array(jsonb_build_object('kind', 'tse_connection', 'scope', 'business', 'reason', 'tse_disconnected'));
    elsif v_conn.environment <> 'live' then
      v_missing := v_missing || jsonb_build_array(jsonb_build_object('kind', 'tse_connection', 'scope', 'business', 'reason', 'tse_test'));
    end if;
    if p_till_id is not null and not exists (select 1 from public.counter_tse_clients c
                                               where c.workspace_id = p_workspace_id and c.till_id = p_till_id) then
      v_missing := v_missing || jsonb_build_array(jsonb_build_object('kind', 'tse_client', 'scope', 'till', 'reason', 'tse_client_missing',
        'till_id', p_till_id));
    end if;
  end if;
  for k in select * from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime
            order by x.scope, x.kind loop
    continue when k.scope = 'till' and p_till_id is null;
    select * into e from public.counter_evidence d
     where d.workspace_id = p_workspace_id and d.kind = k.kind and d.country_code = v_country
       and d.till_id is not distinct from (case when k.scope = 'till' then p_till_id end)
     order by d.recorded_at desc, d.id desc limit 1;
    v_why := case
      when e.id is null then 'missing'
      when e.valid_until is not null and e.valid_until < v_today then 'expired'
      when k.scope = 'till' and e.site_id is distinct from v_site then 'site_changed'
      when k.binds = 'release' and (p_release is not null or p_till_id is not null) and e.binding is distinct from p_release then 'release_changed'
      when k.binds = 'tse' and e.binding is distinct from v_conn.tss_id::text then 'tse_replaced'
      else '' end;
    if v_why <> '' then
      v_missing := v_missing || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', k.kind, 'scope', k.scope, 'reason', v_why,
        'till_id', case when k.scope = 'till' then p_till_id end)));
    end if;
    if e.id is not null then
      v_evidence := v_evidence || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', k.kind, 'scope', k.scope,
        'till_id', e.till_id, 'reference', e.reference, 'valid_until', e.valid_until, 'binding', e.binding,
        'recorded_at', e.recorded_at, 'state', coalesce(nullif(v_why, ''), 'valid'))));
    end if;
  end loop;
  v_required := v_tse or exists (select 1 from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime);
  select * into v_ex from public.counter_exemptions x
   where x.workspace_id = p_workspace_id and x.country_code = v_country and x.expires_at > public.business_now(p_workspace_id)
   order by x.expires_at desc, x.id desc limit 1;
  if v_ex.id is null then
    select max(x.expires_at) into v_lapsed from public.counter_exemptions x
     where x.workspace_id = p_workspace_id and x.country_code = v_country;
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'state', case when not v_required then 'not_required'
                  when jsonb_array_length(v_missing) = 0 then 'commissioned'
                  when v_ex.id is not null then 'exempt'
                  else 'not_commissioned' end,
    'exempt_until', v_ex.expires_at, 'exemption_basis', v_ex.basis, 'exemption_lapsed_at', v_lapsed,
    'tse_environment', v_conn.environment,
    'missing', v_missing, 'evidence', v_evidence,
    'kinds', (select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'scope', x.scope, 'binds', x.binds) order by x.scope, x.kind), '[]'::jsonb)
                from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime)));
end;
$function$
