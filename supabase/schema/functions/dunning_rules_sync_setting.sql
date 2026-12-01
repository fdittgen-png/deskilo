-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.dunning_rules_sync_setting()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_raw text := new.dunning_rules ->> 'first_after_days';
  v_n int;
begin
  if v_raw is null or v_raw !~ '^[0-9]{1,6}$' then return new; end if;
  if tg_op = 'UPDATE' and (old.dunning_rules ->> 'first_after_days') is not distinct from v_raw then
    return new;
  end if;
  v_n := least(greatest(v_raw::int, 1), 365);
  perform public.store_setting(new.id, 'dunning.first_after_days', to_jsonb(v_n), 'dunning rules', auth.uid());
  if v_n <> v_raw::int then
    update public.workspaces
       set dunning_rules = dunning_rules || jsonb_build_object('first_after_days', v_n)
     where id = new.id;
  end if;
  return new;
end;
$function$
