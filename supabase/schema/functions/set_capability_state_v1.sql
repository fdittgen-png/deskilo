-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_capability_state_v1(p_workspace_id uuid, p_key text, p_to text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_from text;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_open int;
begin
  if p_key is distinct from 'accountingConnectors' then
    raise exception 'unknown capability' using errcode = '22023';
  end if;
  if p_to not in ('active', 'servicing', 'retired') then
    raise exception 'unknown state' using errcode = '22023';
  end if;
  -- the connector authority first (signed in, native token, active member,
  -- manageBilling); retiring and reopening are the owner's besides
  v_me := public.accounting_connector_member(p_workspace_id, 'manageBilling');
  -- exclusive: waits for the admissions in flight, and wins over later ones
  perform pg_advisory_xact_lock(public.capability_lock_key(p_workspace_id, p_key));
  select coalesce(
           (select s.state from public.capability_states s
             where s.workspace_id = p_workspace_id and s.capability_key = p_key),
           case when public.feature_effective(p_workspace_id, p_key) then 'active' else 'servicing' end)
    into v_from;
  if v_from = p_to then
    return jsonb_build_object('state', v_from, 'previous', v_from, 'changed', false);
  end if;
  if (v_from, p_to) not in (('active', 'servicing'), ('servicing', 'active'),
                            ('servicing', 'retired'), ('retired', 'servicing')) then
    raise exception 'a capability goes from % to % only through servicing', v_from, p_to
      using errcode = '22023';
  end if;
  if 'retired' in (v_from, p_to) then
    if not public.is_owner_of(p_workspace_id) then
      raise exception 'only the owner retires or reopens a capability' using errcode = '42501';
    end if;
    if v_reason = '' then
      raise exception 'a reason is required' using errcode = '22023';
    end if;
  end if;
  if p_to = 'active' and not public.feature_effective(p_workspace_id, p_key) then
    raise exception 'accounting connections are switched off in this space' using errcode = '0A000';
  end if;
  if p_to = 'retired' then
    -- unresolved = could still complete: prepared or sent, on a live connection
    select count(*) into v_open from public.accounting_deliveries d
      join public.accounting_connections k on k.id = d.connection_id
     where d.workspace_id = p_workspace_id and d.status in ('generated', 'sent')
       and k.revoked_at is null;
    if v_open > 0 then
      raise exception '% deliveries are unresolved: finish them before retiring', v_open
        using errcode = '22023';
    end if;
  end if;
  insert into public.capability_states (workspace_id, capability_key, state, reason, changed_by_member_id, changed_at)
  values (p_workspace_id, p_key, p_to, v_reason, v_me, now())
  on conflict (workspace_id, capability_key) do update
    set state = excluded.state, reason = excluded.reason,
        changed_by_member_id = excluded.changed_by_member_id, changed_at = excluded.changed_at;
  return jsonb_build_object('state', p_to, 'previous', v_from, 'changed', true);
end;
$function$
