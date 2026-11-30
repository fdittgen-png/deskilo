-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_customer_capacity(p_member_id uuid, p_capacity text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_target public.members;
begin
  select * into v_target from public.members where id = p_member_id;
  if v_target.id is null then raise exception 'unknown member'; end if;
  if auth.uid() is null
     or not public.has_permission(v_target.workspace_id, 'issueInvoices') then
    raise exception 'not allowed to set the customer capacity';
  end if;
  if p_capacity is not null and p_capacity not in ('business', 'consumer') then
    raise exception 'unknown customer capacity';
  end if;
  update public.members set customer_capacity = p_capacity
   where id = p_member_id;
end;
$function$
