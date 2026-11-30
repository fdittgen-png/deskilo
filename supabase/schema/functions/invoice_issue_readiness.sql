-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issue_readiness(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text DEFAULT 'full'::text, p_replaces uuid DEFAULT NULL::uuid, p_correction_reason text DEFAULT ''::text)
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_detail text;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'admins may not issue invoices here';
  end if;
  begin
    perform set_config('deskilo.invoice_dry_run', '1', true);
    perform public.create_invoice(
      p_workspace_id, p_member_id, p_period, p_replaces, false, p_kind, true,
      '', '', p_correction_reason);
    -- Issued inside this block: undo it, nothing was missing.
    raise exception 'dry run' using errcode = 'DKI02';
  exception
    when sqlstate 'DKI01' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return string_to_array(v_detail, ',');
    when sqlstate 'DKI02' then
      return '{}'::text[];
  end;
end;
$function$
