-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_profiles(p_workspace_id uuid)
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
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', b.id, 'workspace_id', b.workspace_id, 'issuer_site_id', b.issuer_site_id,
      'authority_mode', b.authority_mode, 'external_system', b.external_system,
      'functional_currency', b.functional_currency,
      'fiscal_year_start_month', b.fiscal_year_start_month,
      'fiscal_year_start_day', b.fiscal_year_start_day,
      'accounting_basis', b.accounting_basis,
      'effective_from', to_char(b.effective_from, 'YYYY-MM-DD'),
      'revision', b.revision)
    order by b.issuer_site_id, b.effective_from)
    from public.book_profiles b where b.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
