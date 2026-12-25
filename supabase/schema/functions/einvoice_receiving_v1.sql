-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receiving_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_state public.einvoice_receive_states;
begin
  if public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageIntegrations') or public.has_permission(p_workspace_id, 'viewFinances')) then
    raise exception 'how receiving stands is for whoever manages the integrations or sees the finances' using errcode = 'DKN01';
  end if;
  select * into v_state from public.einvoice_receive_states where workspace_id = p_workspace_id;
  return jsonb_build_object('receiving', coalesce(v_state.receiving, false), 'ever_on', v_state.workspace_id is not null,
                            'last_success_at', v_state.last_success_at, 'last_error', v_state.last_error);
end;
$function$
