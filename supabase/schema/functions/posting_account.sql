-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_account(p_issuer_site_id uuid, p_role text, p_qualifier text, p_day date)
 RETURNS TABLE(code text, problem text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_account uuid;
begin
  select m.account_id into v_account
    from public.book_mappings m
   where m.issuer_site_id = p_issuer_site_id
     and m.effective_from <= p_day
     and (m.role = p_role || ':' || coalesce(nullif(p_qualifier, ''), '-') or m.role = p_role)
   order by (m.role = p_role) asc, m.effective_from desc
   limit 1;
  return query
    select a.code,
           case when v_account is null then 'unmappedRole'
                when a.id is null or a.issuer_site_id <> p_issuer_site_id or not a.is_posting
                     or not coalesce(public.book_role_takes(p_role || ':-', a.account_type), false) then 'badAccount'
           end
      from (select 1) one
      left join public.book_accounts a on a.id = v_account;
end;
$function$
