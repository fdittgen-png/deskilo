-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_apply(p_body jsonb, p_source uuid, p_event uuid, p_request_ts bigint)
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
  v_user uuid;
  v_ref text;
  v_status text;
  v_revision bigint;
  v_issued timestamptz;
  v_until timestamptz;
  v_epoch timestamptz;
  v_name text;
  v_directory boolean := false;
  v_current public.membership_facts;
begin
  begin
    v_issuer := p_body->>'issuer';
    v_user := (p_body->>'subject')::uuid;
    v_ref := p_body->>'network_id';
    v_status := p_body->>'status';
    v_revision := (p_body->>'revision')::bigint;
    v_issued := (p_body->>'asserted_at')::timestamptz;
    v_until := (p_body->>'valid_until')::timestamptz;
  exception when others then
    return 'malformed';
  end;
  -- The name is optional; when present it is a string the workspaces.name
  -- rule admits, or the fact is not one this home understands.
  if coalesce(jsonb_typeof(p_body->'workspace_name'), 'null') <> 'null' then
    if jsonb_typeof(p_body->'workspace_name') <> 'string' then
      return 'malformed';
    end if;
    v_name := p_body->>'workspace_name';
    if char_length(v_name) not between 1 and 120 or v_name ~ '[[:cntrl:]]' then
      return 'malformed';
    end if;
  end if;
  -- Whether the business keeps its directory on: a boolean, or absent (off).
  if coalesce(jsonb_typeof(p_body->'members_directory'), 'null') <> 'null' then
    if jsonb_typeof(p_body->'members_directory') <> 'boolean' then
      return 'malformed';
    end if;
    v_directory := (p_body->>'members_directory')::boolean;
  end if;
  if p_body->>'kind' is distinct from 'membership_fact' or p_body->>'protocol' is distinct from '1'
     or p_body->>'event_id' is distinct from p_event::text
     or p_body->>'source_installation_id' is distinct from p_source::text
     or p_body->>'target_installation_id' is distinct from public.installation_id()::text
     or v_issuer is null or v_user is null
     or v_status is null or v_status not in ('active', 'paused', 'pending', 'exited', 'tombstone')
     or coalesce(v_revision, 0) < 1 or v_issued is null or v_until is null or v_until <= v_issued
     or not coalesce(public.workspace_network_ref_valid(v_ref), false) then
    return 'malformed';
  end if;
  -- A tombstone keeps no name.
  if v_status = 'tombstone' then
    v_name := null;
    v_directory := false;
  end if;
  -- A workspace installation speaks for its own workspaces only.
  if split_part(v_ref, ':', 1) <> p_source::text then
    return 'foreign_workspace';
  end if;
  -- The subject is a person of THIS home's own identity.
  if not exists (select 1 from public.identity_authority
                  where kind = 'native' and issuer = v_issuer) then
    return 'wrong_issuer';
  end if;
  if v_issued > now() + v_skew or to_timestamp(p_request_ts) < v_issued - v_skew then
    return 'future_assertion';
  end if;
  v_until := least(v_until, v_issued + v_lifetime);
  if v_until + v_skew <= now() then
    return 'expired_assertion';
  end if;
  select enrolled_at into v_epoch from public.enrolled_installations
   where installation_id = p_source and enabled;
  if v_epoch is null then
    return 'unenrolled_source';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('membership_fact:' || v_user || ':' || v_ref, 2563));
  select * into v_current from public.membership_facts
   where user_id = v_user and network_id = v_ref for update;
  -- Linked: the person consented to the source. A tombstone only narrows,
  -- so it also lands on a fact already held.
  if not exists (select 1 from auth.users u where u.id = v_user)
     or (not (p_source in (select t from public.identity_status_linked_targets(v_user) t))
         and (v_status <> 'tombstone' or v_current.revision is null)) then
    return 'unlinked_subject';
  end if;
  if v_current.revision is null then
    insert into public.membership_facts (user_id, network_id, issuer, source_installation_id,
      revision, status, asserted_at, valid_until, enrolment_epoch, event_id, workspace_name, members_directory)
    values (v_user, v_ref, v_issuer, p_source, v_revision, v_status, v_issued, v_until, v_epoch,
      p_event, v_name, v_directory);
    return 'applied';
  end if;
  if v_revision < v_current.revision then
    return 'superseded';
  end if;
  if v_revision = v_current.revision then
    if v_status <> v_current.status or p_source <> v_current.source_installation_id then
      return 'revision_conflict';
    end if;
    if v_issued <= v_current.asserted_at then
      return 'superseded';
    end if;
    update public.membership_facts
       set asserted_at = v_issued, valid_until = v_until, enrolment_epoch = v_epoch,
           event_id = p_event, received_at = now(), workspace_name = v_name,
           members_directory = v_directory
     where user_id = v_user and network_id = v_ref;
    return 'renewed';
  end if;
  update public.membership_facts
     set issuer = v_issuer, source_installation_id = p_source, revision = v_revision,
         status = v_status, asserted_at = v_issued, valid_until = v_until,
         enrolment_epoch = v_epoch, event_id = p_event, received_at = now(),
         workspace_name = v_name, members_directory = v_directory
   where user_id = v_user and network_id = v_ref;
  return 'applied';
end;
$function$
