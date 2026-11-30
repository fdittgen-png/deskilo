-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_issue(p_user uuid, p_status text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_issuer text;
  v_lifetime int := (public.setting_value(null,
    'identity.status_assertion_lifetime_seconds') #>> '{}')::int;
  v_until timestamptz := now() + make_interval(secs => v_lifetime);
  v_target uuid;
  v_event uuid;
  v_revision bigint;
  v_count int := 0;
begin
  if p_user is null or p_status is null or p_status not in ('active', 'suspended', 'erased') then
    raise exception 'an identity status names a person and active, suspended or erased'
      using errcode = '22023';
  end if;
  -- Only the authority of a person's identity asserts their status.
  select issuer into v_issuer from public.identity_authority where kind = 'native';
  if v_issuer is null then
    return 0;
  end if;
  for v_target in select t from public.identity_status_linked_targets(p_user) t loop
    v_event := gen_random_uuid();
    v_revision := nextval('public.identity_status_revision');
    insert into public.identity_status_outbox (event_id, target_installation_id, issuer,
      subject, revision, status, issued_at, valid_until, body)
    values (v_event, v_target, v_issuer, p_user::text, v_revision, p_status, now(), v_until,
      jsonb_build_object('protocol', 1, 'kind', 'identity_status', 'event_id', v_event,
        'source_installation_id', public.installation_id(),
        'target_installation_id', v_target, 'issuer', v_issuer, 'subject', p_user::text,
        'revision', v_revision, 'status', p_status, 'issued_at', now(),
        'valid_until', v_until));
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$function$
