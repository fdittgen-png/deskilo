-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_refusals_leave_with_member()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from public.billing_refusals r
   where r.member_id = new.id and r.kind in ('subscription', 'usage')
     and r.period > to_char(public.workspace_today(new.workspace_id), 'YYYY-MM');
  return new;
end;
$function$
