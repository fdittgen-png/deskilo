-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.financial_command_outcome_v1(p_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_r public.financial_command_receipts;
  v_ev public.events;
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed to issue invoices';
  end if;
  select * into v_r from public.financial_command_receipts r
   where r.workspace_id = p_workspace_id
     and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if not found then return jsonb_build_object('state', 'not_observed'); end if;
  if v_r.state = 'applied' then
    return jsonb_build_object('state', 'applied', 'command_kind', v_r.command_kind,
      'invoice_id', coalesce(v_r.invoice_id, v_r.subject_invoice_id));
  end if;
  select * into v_ev from public.events e
   where e.id = v_r.event_id and e.workspace_id = p_workspace_id;
  if v_ev.status = 'confirmed' then
    if v_r.command_kind = 'invoice_issue' then
      if v_ev.payload ? 'invoice_id' then
        return jsonb_build_object('state', 'applied', 'command_kind', v_r.command_kind,
          'invoice_id', v_ev.payload->>'invoice_id');
      end if;
    else
      return jsonb_build_object('state', 'applied', 'command_kind', v_r.command_kind,
        'invoice_id', v_r.subject_invoice_id);
    end if;
  elsif v_ev.status in ('rejected', 'expired') then
    return jsonb_build_object('state', 'refused', 'command_kind', v_r.command_kind,
      'event_id', v_r.event_id, 'event_status', v_ev.status);
  end if;
  return jsonb_build_object('state', 'pending', 'command_kind', v_r.command_kind,
    'event_id', v_r.event_id, 'event_status', coalesce(v_ev.status, 'pending'));
end;
$function$
