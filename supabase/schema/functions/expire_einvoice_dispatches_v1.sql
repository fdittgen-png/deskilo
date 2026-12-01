-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expire_einvoice_dispatches_v1(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_n integer;
begin
  update public.invoice_transmissions set phase = 'uncertain'
    where workspace_id = p_workspace_id and phase = 'sent'
      and deadline is not null and deadline < now();
  get diagnostics v_n = row_count;
  return v_n;
end;
$function$
