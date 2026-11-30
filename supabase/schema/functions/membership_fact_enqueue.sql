-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_enqueue(p_state membership_fact_state)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_home record;
  v_event uuid := gen_random_uuid();
  v_until timestamptz := now() + make_interval(secs =>
    (public.setting_value(null, 'identity.status_assertion_lifetime_seconds') #>> '{}')::int);
  v_name text;
begin
  select * into v_home from public.membership_fact_home();
  if v_home.home_installation_id is null then
    return 0;
  end if;

  -- A renewal waits behind the event of the same assertion that has not been sent yet.
  if exists (select 1 from public.membership_fact_outbox o
              where o.issuer = p_state.issuer and o.subject = p_state.subject
                and o.network_id = p_state.network_id and o.revision = p_state.revision
                and o.state = 'pending') then
    return 0;
  end if;
  -- The name as this installation holds it; a tombstone carries none, and a
  -- name the home would refuse is left out rather than sinking the fact.
  if p_state.status <> 'tombstone' then
    select w.name into v_name from public.workspaces w
     where w.network_id = p_state.network_id
       and char_length(w.name) between 1 and 120 and w.name !~ '[[:cntrl:]]';
  end if;
  insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject,
    network_id, revision, status, asserted_at, valid_until, body)
  values (v_event, v_home.home_installation_id, p_state.issuer, p_state.subject, p_state.network_id,
    p_state.revision, p_state.status, now(), v_until,
    jsonb_build_object('protocol', 1, 'kind', 'membership_fact', 'event_id', v_event,
      'source_installation_id', public.installation_id(),
      'target_installation_id', v_home.home_installation_id,
      'issuer', p_state.issuer, 'subject', p_state.subject, 'network_id', p_state.network_id,
      'revision', p_state.revision, 'status', p_state.status,
      'asserted_at', now(), 'valid_until', v_until)
    || case when v_name is not null then jsonb_build_object('workspace_name', v_name)
            else '{}'::jsonb end
    || case when p_state.status <> 'tombstone' then jsonb_build_object('members_directory', coalesce((
         select public.feature_effective(w.id, 'membersDirectory') from public.workspaces w
          where w.network_id = p_state.network_id), false)) else '{}'::jsonb end);
  update public.membership_fact_state set last_asserted_at = now()
   where issuer = p_state.issuer and subject = p_state.subject and network_id = p_state.network_id;
  return 1;
end;
$function$
