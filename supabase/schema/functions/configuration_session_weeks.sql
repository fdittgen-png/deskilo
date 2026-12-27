-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_session_weeks(p_workspace_id uuid, p_rows jsonb, p_mode text, p_write boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_in jsonb; v_own int; v_code text;
begin
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then return '[]'::jsonb; end if;
  v_in := p_rows->0->'generate_weeks_ahead';
  if jsonb_array_length(p_rows) > 1 or coalesce(v_in #>> '{}', '') !~ '^([1-9]|[1-4][0-9]|5[0-2])$' then
    perform public.refuse('DKG11', '{"field": "session_settings"}'::jsonb, 'the weeks the timetable is made ahead are one number from 1 to 52');
  end if;
  select s.generate_weeks_ahead into v_own from public.session_settings s where s.workspace_id = p_workspace_id;
  if v_own = (v_in #>> '{}')::int then return '[]'::jsonb; end if;
  v_code := case when v_own is not null and p_mode = 'merge' then 'kept_here' when not public.feature_effective(p_workspace_id, 'sessions') then 'feature' end;
  if not p_write then
    return jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('scope', 'row', 'op', case when v_own is null then 'add' else 'change' end, 'key', 'generate_weeks_ahead', 'reason', v_code))
      || jsonb_build_object('before', case when v_own is not null then jsonb_build_object('generate_weeks_ahead', v_own) end, 'attention', v_code is not null,
           'after', jsonb_build_object('generate_weeks_ahead', case when v_code = 'kept_here' then to_jsonb(v_own) else v_in end)));
  elsif v_code is not null then
    return jsonb_build_array(jsonb_build_object('entity', 'session_settings', 'code', v_code, 'name', 'generate_weeks_ahead', 'reason', 'the timetable is made as far ahead as it is here'));
  end if;
  insert into public.session_settings (workspace_id, generate_weeks_ahead) values (p_workspace_id, (v_in #>> '{}')::int)
  on conflict (workspace_id) do update set generate_weeks_ahead = excluded.generate_weeks_ahead;
  return '[]'::jsonb;
end;
$function$
