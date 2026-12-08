-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_mirror_credit_uses()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    delete from public.session_entitlement_uses
     where workspace_id = old.workspace_id and legacy ->> 'table' = 'member_credit_uses' and legacy ->> 'id' = old.id::text;
    perform public.use_catalogue_put_credit(old.credit_id);
    return old;
  end if;
  perform public.use_catalogue_put_credit_use(new);
  -- the carnet's half-days left move with its uses
  perform public.use_catalogue_put_credit(new.credit_id);
  return new;
end
$function$
