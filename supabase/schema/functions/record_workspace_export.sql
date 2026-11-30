-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_workspace_export(p_workspace_id uuid, p_sha256 text, p_row_count integer)
 RETURNS workspace_recovery_evidence
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.workspace_recovery_evidence;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace records its export'
      using errcode = '42501';
  end if;
  if p_sha256 is null or p_sha256 !~ '^[0-9A-Fa-f]{64}$' then
    raise exception 'an export hash is 64 hexadecimal characters' using errcode = '22023';
  end if;
  if p_row_count is null or p_row_count < 0 then
    raise exception 'an export holds zero rows or more' using errcode = '22023';
  end if;
  insert into public.workspace_recovery_evidence (workspace_id, kind, recorded_by, sha256, row_count)
  values (p_workspace_id, 'export', auth.uid(), lower(p_sha256), p_row_count)
  returning * into v;
  return v;
end;
$function$
