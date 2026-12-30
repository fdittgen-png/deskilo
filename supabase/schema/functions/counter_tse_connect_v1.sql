-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_connect_v1(p_workspace_id uuid, p_tss_id uuid, p_environment text, p_secrets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_me uuid;
  v_key text;
  v_value text;
  v_name text;
  v_id uuid;
  v_config jsonb := '{}'::jsonb;
  v_had jsonb;
begin
  if not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner connects the business''s TSE');
  end if;
  if p_tss_id is null or coalesce(p_environment, '') not in ('test', 'live')
     or (p_secrets is not null and jsonb_typeof(p_secrets) <> 'object') then
    perform public.refuse('DKL02', '{"reason": "tse_connection"}'::jsonb, 'a TSE connection names its TSS, test or live, and its secrets');
  end if;
  if p_environment = 'live' then perform public.refuse_outside_with_chosen_date(p_workspace_id, 'live_tse'); end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  select config into v_had from public.counter_tse_connections where workspace_id = p_workspace_id;
  v_config := coalesce(v_had, '{}'::jsonb);
  foreach v_key in array public.counter_tse_secret_keys() loop
    v_value := nullif(btrim(coalesce(p_secrets ->> v_key, '')), '');
    continue when v_value is null;
    v_name := public.counter_tse_secret_name(p_workspace_id, v_key);
    select id into v_id from vault.secrets where name = v_name;
    if v_id is null then
      perform vault.create_secret(v_value, v_name, 'DesKilo TSE credential');
    else
      perform vault.update_secret(v_id, v_value);
    end if;
    v_config := v_config || jsonb_build_object(v_key, 'vault');
  end loop;
  insert into public.counter_tse_connections (workspace_id, tss_id, environment, config, connected_by_member_id)
  values (p_workspace_id, p_tss_id, p_environment, v_config, v_me)
  on conflict (workspace_id) do update
    set tss_id = excluded.tss_id, environment = excluded.environment, config = excluded.config,
        connected_by_member_id = excluded.connected_by_member_id;
  return public.counter_tse_status_v1(p_workspace_id);
end;
$function$
