-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_reconcile()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_issuer text;
  v_every interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int);
  v_pair record;
  v_state public.membership_fact_state;
  v_changed int := 0;
  v_renewed int := 0;
begin
  select issuer into v_issuer from public.identity_authority where kind = 'oidc';
  if v_issuer is null then
    return jsonb_build_object('changed', 0, 'renewed', 0, 'authority', 'native');
  end if;
  for v_pair in
    select m.workspace_id, m.user_id from public.members m
      join public.identity_bindings b on b.local_user_id = m.user_id
       and b.installation_id = public.installation_id() and b.issuer = v_issuer
    union
    select split_part(s.network_id, ':', 2)::uuid, b.local_user_id
      from public.membership_fact_state s
      join public.identity_bindings b on b.issuer = s.issuer and b.subject = s.subject
       and b.installation_id = public.installation_id()
     where s.issuer = v_issuer and s.status <> 'tombstone' loop
    v_changed := v_changed + public.membership_fact_produce(v_pair.workspace_id, v_pair.user_id);
  end loop;
  for v_state in select s.* from public.membership_fact_state s
                  where s.issuer = v_issuer and s.status <> 'tombstone'
                    and not exists (select 1 from public.identity_bindings b
                                     where b.issuer = s.issuer and b.subject = s.subject
                                       and b.installation_id = public.installation_id()) loop
    update public.membership_fact_state
       set revision = nextval('public.membership_fact_revision'), status = 'tombstone',
           last_asserted_at = null
     where issuer = v_state.issuer and subject = v_state.subject and network_id = v_state.network_id
    returning * into v_state;
    v_changed := v_changed + public.membership_fact_enqueue(v_state);
  end loop;
  for v_state in select s.* from public.membership_fact_state s
                  where s.issuer = v_issuer
                    and ((s.status <> 'tombstone'
                          and (s.last_asserted_at is null or s.last_asserted_at <= now() - v_every))
                         or (s.status = 'tombstone' and s.last_asserted_at is null)) loop
    v_renewed := v_renewed + public.membership_fact_enqueue(v_state);
  end loop;
  return jsonb_build_object('changed', v_changed, 'renewed', v_renewed);
end;
$function$
