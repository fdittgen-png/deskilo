-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issue_draft(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text DEFAULT 'full'::text, p_replaces uuid DEFAULT NULL::uuid, p_correction_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_detail text;
  v_id uuid;
  v_parties jsonb;
  v_sending boolean;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'admins may not issue invoices here' using errcode = 'DKN01';
  end if;
  -- whether a platform is stored, and nothing else about it: whoever issues may not read its settings
  v_sending := exists (select 1 from public.einvoice_credentials c where c.workspace_id = p_workspace_id);
  begin
    perform set_config('deskilo.invoice_dry_run', '1', true);
    v_id := public.create_invoice(
      p_workspace_id, p_member_id, p_period, p_replaces, false, p_kind, true,
      '', '', p_correction_reason);
    select i.parties into v_parties from public.invoices i where i.id = v_id;
    -- Issued inside this block: undo it, carrying the parties out.
    raise exception using message = 'dry run', errcode = 'DKI02',
      detail = coalesce(v_parties, '{}'::jsonb)::text;
  exception
    when sqlstate 'DKI01' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return jsonb_build_object('missing', to_jsonb(string_to_array(v_detail, ',')),
                                'parties', null, 'sending_in_use', v_sending);
    when sqlstate 'DKI02' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return jsonb_build_object('missing', '[]'::jsonb, 'parties', v_detail::jsonb, 'sending_in_use', v_sending);
  end;
end;
$function$
