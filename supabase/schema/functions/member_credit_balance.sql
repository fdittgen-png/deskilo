-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_credit_balance(p_member_id uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not exists (
       select 1 from public.members m
        where m.id = p_member_id
          and (m.user_id = auth.uid()
               or public.has_permission(m.workspace_id, 'viewFinances')
               or public.has_permission(m.workspace_id, 'issueInvoices'))) then
    raise exception 'not allowed to read this member''s carnets';
  end if;
  return public.member_credit_balance_of(p_member_id, p_at);
end;
$function$
