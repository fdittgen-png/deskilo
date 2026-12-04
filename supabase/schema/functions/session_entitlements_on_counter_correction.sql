-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_counter_correction()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_units int;
begin
  -- whether or not the session passes are on: a corrected sale never leaves its passes to be used again
  if new.corrects_line_id is null then
    return null;
  end if;
  v_units := floor(new.quantity)::int;
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.id in (
     select x.id from public.session_entitlements x
      where x.workspace_id = new.workspace_id and x.source_kind = 'counter' and x.source_line_id = new.corrects_line_id
        and x.state <> 'revoked'
      order by (select count(*) from public.session_entitlement_uses u where u.entitlement_id = x.id and u.state = 'used'),
               x.source_unit desc
      limit v_units);
  return null;
end;
$function$
