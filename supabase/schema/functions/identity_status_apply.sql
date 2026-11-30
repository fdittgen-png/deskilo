-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_apply(p_body jsonb, p_source uuid, p_event uuid, p_request_ts bigint)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_skew interval := make_interval(secs =>
    (public.setting_value(null, 'identity.clock_skew_seconds') #>> '{}')::int);
  v_lifetime interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_assertion_lifetime_seconds') #>> '{}')::int);
  v_issuer text;
  v_subject text;
  v_status text;
  v_revision bigint;
  v_issued timestamptz;
  v_until timestamptz;
  v_current public.identity_status_assertions;
  v_held boolean := false;
begin
  begin
    v_issuer := p_body->>'issuer';
    v_subject := p_body->>'subject';
    v_status := p_body->>'status';
    v_revision := (p_body->>'revision')::bigint;
    v_issued := (p_body->>'issued_at')::timestamptz;
    v_until := (p_body->>'valid_until')::timestamptz;
  exception when others then
    return 'malformed';
  end;
  if p_body->>'kind' is distinct from 'identity_status' or p_body->>'protocol' is distinct from '1'
     or p_body->>'event_id' is distinct from p_event::text
     or p_body->>'source_installation_id' is distinct from p_source::text
     or p_body->>'target_installation_id' is distinct from public.installation_id()::text
     or v_issuer is null or coalesce(v_subject, '') = '' or length(v_subject) > 255
     or v_status is null or v_status not in ('active', 'suspended', 'erased')
     or coalesce(v_revision, 0) < 1 or v_issued is null or v_until is null
     or v_until <= v_issued then
    return 'malformed';
  end if;
  if not exists (select 1 from public.identity_authority
                  where kind = 'oidc' and issuer = v_issuer) then
    return 'wrong_issuer';
  end if;
  if v_issued > now() + v_skew or to_timestamp(p_request_ts) < v_issued - v_skew then
    return 'future_assertion';
  end if;
  -- The issuer's clock sets the deadline; a shorter lifetime here shortens it.
  v_until := least(v_until, v_issued + v_lifetime);
  if v_until + v_skew <= now() then
    return 'expired_assertion';
  end if;
  if not exists (select 1 from public.identity_bindings b
                  where b.installation_id = public.installation_id()
                    and b.issuer = v_issuer and b.subject = v_subject
                    and (b.status = 'active' or v_status <> 'active')) then
    -- a status for a subject not bound yet is kept only when the home says it
    if v_status = 'active'
       or p_source is distinct from (select h.home_installation_id from public.membership_fact_home() h) then
      return 'unlinked_subject';
    end if;
    v_held := true;
  end if;
  select * into v_current from public.identity_status_assertions
   where issuer = v_issuer and subject = v_subject for update;
  if v_current.revision is not null
     and (v_current.status = 'erased' or v_current.revision >= v_revision) then
    return 'superseded';
  end if;
  insert into public.identity_status_assertions as a (issuer, subject, revision, status,
    asserted_at, valid_until, source_installation_id, event_id)
  values (v_issuer, v_subject, v_revision, v_status, v_issued, v_until, p_source, p_event)
  on conflict (issuer, subject) do update
    set revision = excluded.revision, status = excluded.status,
        asserted_at = excluded.asserted_at, valid_until = excluded.valid_until,
        source_installation_id = excluded.source_installation_id,
        event_id = excluded.event_id, received_at = now();
  perform public.identity_status_enforce(v_issuer, v_subject);
  return case when v_held then 'held' else 'applied' end;
end;
$function$
