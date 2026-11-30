-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_invoice_outcome(p_result jsonb, p_data jsonb, p_invoice_id uuid, p_must_read_back boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text := public.mcp_request_outcome(p_result);
  v_invoice uuid := coalesce((p_data->>'invoice_id')::uuid, p_invoice_id);
begin
  if p_must_read_back and v_status = 'completed' and public.mcp_invoice_view(v_invoice) is null then
    raise exception 'the invoice could not be read back';
  end if;
  return public.mcp_outcome(v_status, p_data || coalesce(public.mcp_invoice_view(v_invoice), '{}'::jsonb));
end;
$function$
