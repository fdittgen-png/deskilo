-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_evidence_record_v1(p_workspace_id uuid, p_till_id uuid, p_kind text, p_reference text, p_release text, p_valid_until date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_country text;
  v_regime text;
  v_kind public.counter_evidence_kinds;
  v_till public.counter_tills;
  v_binding text;
  v_tss uuid;
  v_row public.counter_evidence;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner records the commissioning evidence');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  select * into v_kind from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime and x.kind = p_kind;
  if v_kind.kind is null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'evidence_kind', 'kind', p_kind), 'this evidence is not one the country names');
  end if;
  if p_till_id is not null then
    select * into v_till from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id and t.active;
  end if;
  if (v_kind.scope = 'till') <> (v_till.id is not null) or (v_kind.scope = 'business' and p_till_id is not null) then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'evidence_scope', 'scope', v_kind.scope),
      'evidence of a till names an active till; evidence of the business names none');
  end if;
  if char_length(btrim(coalesce(p_reference, ''))) not between 1 and 200 then
    perform public.refuse('DKL02', '{"reason": "evidence_reference"}'::jsonb, 'evidence is recorded with its reference');
  end if;
  if v_kind.binds = 'release' then
    v_binding := nullif(btrim(coalesce(p_release, '')), '');
    if v_binding is null or char_length(v_binding) > 100 then
      perform public.refuse('DKL02', '{"reason": "evidence_release"}'::jsonb, 'this evidence names the app release it covers');
    end if;
  elsif v_kind.binds = 'tse' then
    select c.tss_id into v_tss from public.counter_tse_connections c where c.workspace_id = p_workspace_id;
    if v_tss is null then
      perform public.refuse('DKL02', '{"reason": "tse_disconnected"}'::jsonb, 'this evidence is recorded for the connected TSE');
    end if;
    v_binding := v_tss::text;
  end if;
  if p_valid_until is not null and p_valid_until < public.workspace_today(p_workspace_id) then
    perform public.refuse('DKL02', '{"reason": "evidence_valid_until"}'::jsonb, 'evidence already expired is not recorded');
  end if;
  insert into public.counter_evidence (workspace_id, till_id, country_code, kind, reference, site_id, binding, valid_until, recorded_by_member_id)
  values (p_workspace_id, v_till.id, v_country, v_kind.kind, btrim(p_reference), v_till.site_id, v_binding, p_valid_until, v_me)
  returning * into v_row;
  return jsonb_strip_nulls(jsonb_build_object('id', v_row.id, 'kind', v_row.kind, 'till_id', v_row.till_id, 'reference', v_row.reference,
    'binding', v_row.binding, 'valid_until', v_row.valid_until, 'recorded_at', v_row.recorded_at));
end;
$function$
