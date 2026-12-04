-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_required()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid := (to_jsonb(new) ->> 'workspace_id')::uuid;
begin
  if (select w.country_code from public.workspaces w where w.id = v_ws) is distinct from 'FR'
     or coalesce(public.setting_value(v_ws, 'counter.fiscal_obligation') #>> '{}', 'register_required') <> 'register_required'
     or public.feature_effective(v_ws, 'counterIscaFr') then
    return new;
  end if;
  perform public.refuse('DKL01', jsonb_build_object('reason', 'adapter_off', 'operation', tg_table_name, 'country', 'FR'),
                        'the till journal is off where a fiscal register is required');
  return new;
end;
$function$
