-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_commissioning_mode_set_v1(p_workspace_id uuid, p_mode text, p_release text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_release text := nullif(btrim(coalesce(p_release, '')), '');
  v_missing jsonb := '[]'::jsonb;
  v_state jsonb;
  t public.counter_tills;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner switches the commissioning mode');
  end if;
  if coalesce(p_mode, '') not in ('warn', 'enforce') then
    perform public.refuse('DKL02', '{"reason": "commissioning_mode"}'::jsonb, 'the commissioning warns or is enforced');
  end if;
  if p_mode = 'enforce' then
    v_state := public.counter_commissioning_state(p_workspace_id, null, v_release);
    if v_state ->> 'state' = 'not_commissioned' then
      v_missing := v_missing || (v_state -> 'missing');
    end if;
    for t in select * from public.counter_tills x where x.workspace_id = p_workspace_id and x.active order by x.id loop
      v_state := public.counter_commissioning_state(p_workspace_id, t.id, v_release);
      if v_state ->> 'state' = 'not_commissioned' then
        v_missing := v_missing || (select coalesce(jsonb_agg(m), '[]'::jsonb) from jsonb_array_elements(v_state -> 'missing') m
                                    where m ->> 'scope' = 'till');
      end if;
    end loop;
    if jsonb_array_length(v_missing) > 0 then
      perform public.refuse('DKL01', jsonb_build_object('reason', 'enforce_not_commissioned', 'missing', v_missing),
        'the commissioning is enforced only once its evidence or an exemption is in place');
    end if;
    perform set_config('deskilo.counter_commissioning_switch', 'on', true);
  end if;
  perform public.store_setting(p_workspace_id, 'counter.commissioning_mode', to_jsonb(p_mode), 'switched by the owner', auth.uid());
  perform set_config('deskilo.counter_commissioning_switch', '', true);
  return jsonb_build_object('mode', public.counter_commissioning_mode(p_workspace_id));
end;
$function$
