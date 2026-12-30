-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_reconciliation_finish_v1(p_workspace_id uuid, p_lease_token uuid, p_result jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_state public.payment_reconciliation_state;
  v_result jsonb := case when jsonb_typeof(p_result) = 'object' then p_result else '{}'::jsonb end;
  v_counts jsonb := '{}'::jsonb;
  v_malformed text[] := '{}';
  v_key text;
  v_unreadable jsonb;
begin
  select * into v_state from public.payment_reconciliation_state
   where workspace_id = p_workspace_id
   for update;
  if not found or v_state.lease_token is distinct from p_lease_token then
    return false;
  end if;
  foreach v_key in array array['read', 'settled', 'ended', 'left', 'abandoned'] loop
    if v_result ? v_key and not (jsonb_typeof(v_result -> v_key) = 'number'
                                 and (v_result ->> v_key) ~ '^[0-9]{1,9}$') then
      v_malformed := v_malformed || v_key;
      v_counts := v_counts || jsonb_build_object(v_key, 0);
    else
      v_counts := v_counts || jsonb_build_object(v_key, coalesce((v_result ->> v_key)::integer, 0));
    end if;
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('intent', i.id, 'reason', e ->> 'reason')
                            order by i.id), '[]'::jsonb)
    into v_unreadable
    from jsonb_array_elements(case when jsonb_typeof(v_result -> 'unreadable') = 'array'
                                   then v_result -> 'unreadable' else '[]'::jsonb end) e
    join public.payment_intents i
      on i.id::text = e ->> 'intent' and i.workspace_id = p_workspace_id
   where i.id = any (v_state.claimed)
     and e ->> 'reason' in ('unreachable', 'refused', 'not_configured', 'unknown_order', 'mismatch',
                            'unexpected_answer', 'record_failed', 'approved_not_captured');
  insert into public.payment_reconciliation_checks
    (intent_id, workspace_id, last_checked_at, checks, seen_state, seen_client)
  select i.id, p_workspace_id, now(),
         case when i.created_at < now() - public.payment_open_lifetime(i.provider) then 1 else 0 end,
         case when e ->> 'seen_state' ~ '^[A-Z_]{1,32}$' then e ->> 'seen_state' end,
         case when e ->> 'seen_client' ~ '^[0-9a-f]{16,64}$' then e ->> 'seen_client' end
    from jsonb_array_elements(case when jsonb_typeof(v_result -> 'read_items') = 'array'
                                   then v_result -> 'read_items' else '[]'::jsonb end) e
    join public.payment_intents i
      on i.id::text = e ->> 'intent' and i.workspace_id = p_workspace_id
   where i.id = any (v_state.claimed)
  on conflict (intent_id) do update
    set last_checked_at = excluded.last_checked_at,
        checks = public.payment_reconciliation_checks.checks + excluded.checks,
        seen_state = coalesce(excluded.seen_state, public.payment_reconciliation_checks.seen_state),
        seen_client = coalesce(excluded.seen_client, public.payment_reconciliation_checks.seen_client);
  -- #4136 -- those who read the finances are told once per attempt left
  -- unreadable; a later run names its latest reason; a read ends the notice.
  perform public.payment_attempt_notice(p_workspace_id, (u ->> 'intent')::uuid, u ->> 'reason')
     from jsonb_array_elements(v_unreadable) u;
  perform public.payment_attempt_notice_end(i.id, 'read')
     from public.payment_intents i
    where i.id = any (v_state.claimed) and i.workspace_id = p_workspace_id
      and i.id::text in (select e ->> 'intent'
                           from jsonb_array_elements(case when jsonb_typeof(v_result -> 'read_items') = 'array'
                                                          then v_result -> 'read_items' else '[]'::jsonb end) e)
      and not exists (select 1 from jsonb_array_elements(v_unreadable) u where u ->> 'intent' = i.id::text);
  delete from public.payment_reconciliation_checks c
   using public.payment_intents i
   where c.intent_id = i.id and c.workspace_id = p_workspace_id and i.status <> 'created'
     and not exists (select 1 from public.payment_adjustments a where a.intent_id = i.id and a.state = 'open');
  insert into public.payment_reconciliation_runs
    (workspace_id, started_at, read_count, settled_count, ended_count, left_count,
     abandoned_count, unreadable_count, unreadable, malformed)
  values (p_workspace_id,
          coalesce(v_state.last_attempt_at, now()),
          (v_counts ->> 'read')::integer, (v_counts ->> 'settled')::integer,
          (v_counts ->> 'ended')::integer, (v_counts ->> 'left')::integer,
          (v_counts ->> 'abandoned')::integer,
          jsonb_array_length(v_unreadable), v_unreadable, v_malformed);
  update public.payment_reconciliation_state
     set lease_token = null, lease_until = null, claimed = '{}',
         last_finish_at = now(),
         last_error = case when cardinality(v_malformed) > 0 then 'malformed counts' else null end
   where workspace_id = p_workspace_id;
  return true;
end;
$function$
