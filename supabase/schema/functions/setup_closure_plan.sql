-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_closure_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_days date[];
  v_new jsonb;
  v_closed jsonb;
begin
  if coalesce(p_args->>'days', '') !~ '^\s*\d{4}-\d{2}-\d{2}(\s*,\s*\d{4}-\d{2}-\d{2})*\s*$' then
    raise exception 'days are YYYY-MM-DD dates separated by commas' using errcode = '22023';
  end if;
  begin
    select array_agg(distinct trim(x)::date) into v_days from unnest(string_to_array(p_args->>'days', ',')) x;
  exception when invalid_datetime_format or datetime_field_overflow then
    raise exception 'days are YYYY-MM-DD dates separated by commas' using errcode = '22023';
  end;
  select coalesce(jsonb_agg(to_char(d, 'YYYY-MM-DD') order by d) filter (where cd.id is null), '[]'::jsonb),
         coalesce(jsonb_agg(to_char(d, 'YYYY-MM-DD') order by d) filter (where cd.id is not null), '[]'::jsonb)
    into v_new, v_closed
    from unnest(v_days) d
    left join public.closure_days cd on cd.workspace_id = p_workspace_id and cd.day = d;
  return jsonb_build_object('days', v_new, 'reason', coalesce(p_args->>'reason', ''),
    'revision', md5(v_closed::text));
end;
$function$
