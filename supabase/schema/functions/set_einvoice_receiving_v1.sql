-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_einvoice_receiving_v1(p_workspace_id uuid, p_on boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_obstacle text;
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'only someone who manages the integrations turns receiving on or off' using errcode = 'DKN01';
  end if;
  if coalesce(p_on, false) then
    v_obstacle := public.einvoice_receive_obstacle(p_workspace_id);
    if v_obstacle is not null then
      raise exception 'suppliers'' invoices cannot be received yet' using errcode = 'DKI14', detail = v_obstacle;
    end if;
    -- two businesses can have been connected to one account before that was refused
    perform public.einvoice_require_own_account(p_workspace_id, null, '{}'::jsonb);
    -- turned on again: the next round comes now, not after the wait of an old failure
    insert into public.einvoice_receive_states as s (workspace_id, receiving, receiving_since) values (p_workspace_id, true, now())
    on conflict (workspace_id) do update set receiving = true, receiving_since = now(), failures = 0, next_attempt_at = null, last_error = null
      where not s.receiving;
  else
    update public.einvoice_receive_states set receiving = false, lease_token = null, lease_until = null
     where workspace_id = p_workspace_id;
  end if;
end;
$function$
