-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_chart(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'viewFinances')
             or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'only someone who reads this workspace''s finances reads its books'
      using errcode = '42501';
  end if;
  return jsonb_build_object(
    'accounts', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'workspace_id', a.workspace_id, 'issuer_site_id', a.issuer_site_id,
        'code', a.code, 'name', a.name, 'account_type', a.account_type,
        'is_posting', a.is_posting, 'origin', a.origin, 'revision', a.revision)
      order by a.issuer_site_id, a.code)
      from public.book_accounts a where a.workspace_id = p_workspace_id), '[]'::jsonb),
    'mappings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'workspace_id', m.workspace_id, 'issuer_site_id', m.issuer_site_id,
        'role', m.role, 'account_id', m.account_id,
        'effective_from', to_char(m.effective_from, 'YYYY-MM-DD'), 'revision', m.revision)
      order by m.issuer_site_id, m.role, m.effective_from)
      from public.book_mappings m where m.workspace_id = p_workspace_id), '[]'::jsonb));
end;
$function$
