-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_invoice_credit(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
begin
  select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = p_invoice_id;
  return jsonb_build_object('given_back', true, 'credit_note_id',
    public.invoice_credit_note_whole_core(p_workspace_id, p_invoice_id, v_actor,
                                          md5('place_invoice_back:' || p_invoice_id::text)::uuid));
exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
            or sqlstate 'DKI04' then
  return jsonb_build_object('given_back', false, 'credit_open', true);
end;
$function$
