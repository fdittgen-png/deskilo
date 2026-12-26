-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_customer_missing(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_missing text := public.setup_goal_invoice_missing(p_workspace_id, null);
  v_member uuid;
begin
  if v_missing is not null then return v_missing; end if;
  for v_member in
    select m.id from public.members m
     where m.workspace_id = p_workspace_id and not m.is_owner and public.billing_customer_ok(p_workspace_id, m.id)
       and not public.is_sample_record('members', m.id)
     order by m.status = 'customer' desc, m.joined_at
  loop
    if public.setup_goal_invoice_missing(p_workspace_id, v_member) is null then return null; end if;
  end loop;
  return 'no_customer';
end;
$function$
