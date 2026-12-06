-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_payment_details_checked()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old jsonb := case when tg_op = 'UPDATE' then coalesce(old.payment_instructions, '{}'::jsonb) else '{}'::jsonb end;
  v_changed jsonb;
begin
  select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into v_changed
    from jsonb_each(coalesce(new.payment_instructions, '{}'::jsonb)) e
   where e.value is distinct from v_old->e.key;
  perform public.payment_details_refuse(v_changed, public.banking_scheme_of(new.country_code, public.workspace_today(new.id)));
  return new;
end;
$function$
