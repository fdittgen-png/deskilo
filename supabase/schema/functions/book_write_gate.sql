-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_write_gate(p_workspace_id uuid, p_issuer_site_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing sets the books' using errcode = '42501';
  end if;
  if not public.feature_operation_allowed(p_workspace_id, 'accountingBook', 'accept_new') then
    raise exception 'the accounting book is not switched on' using errcode = '42501';
  end if;
  if not exists (select 1 from public.sites s
                  where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this workspace' using errcode = '42501';
  end if;
end;
$function$
