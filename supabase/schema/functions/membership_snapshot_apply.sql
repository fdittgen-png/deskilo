-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_snapshot_apply(p_body jsonb, p_source uuid, p_event uuid, p_request_ts bigint)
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
  v_snapshot uuid;
  v_watermark bigint;
  v_page int;
  v_pages int;
  v_count int;
  v_hash text;
  v_issued timestamptz;
  v_until timestamptz;
  v_entries jsonb;
  v_epoch timestamptz;
  v_mark public.membership_snapshot_watermarks;
  v_staged public.membership_snapshot_pages;
  v_all jsonb;
  v_removed int;
begin
  begin
    v_issuer := p_body->>'issuer';
    v_snapshot := (p_body->>'snapshot_id')::uuid;
    v_watermark := (p_body->>'watermark')::bigint;
    v_page := (p_body->>'page')::int;
    v_pages := (p_body->>'pages')::int;
    v_count := (p_body->>'count')::int;
    v_hash := p_body->>'hash';
    v_issued := (p_body->>'asserted_at')::timestamptz;
    v_until := (p_body->>'valid_until')::timestamptz;
    v_entries := p_body->'entries';
  exception when others then
    return 'malformed';
  end;
  if p_body->>'kind' is distinct from 'membership_snapshot' or p_body->>'protocol' is distinct from '1'
     or p_body->>'event_id' is distinct from p_event::text
     or p_body->>'source_installation_id' is distinct from p_source::text
     or p_body->>'target_installation_id' is distinct from public.installation_id()::text
     or v_issuer is null or v_snapshot is null or coalesce(v_watermark, -1) < 0
     or coalesce(v_page, 0) < 1 or v_pages is null or v_page > v_pages
     or coalesce(v_count, -1) < 0 or coalesce(v_hash, '') !~ '^[0-9a-f]{64}$'
     or v_issued is null or v_until is null or v_until <= v_issued
     or jsonb_typeof(v_entries) is distinct from 'array' then
    return 'malformed';
  end if;
  if jsonb_array_length(v_entries) > v_count then
    return 'malformed';
  end if;
  -- Every entry is [subject, network id, revision 1..watermark, live status].
  if (exists (select 1 from jsonb_array_elements(v_entries) e
               where (case when jsonb_typeof(e) <> 'array' then true
                           when jsonb_array_length(e) <> 4 then true
                           when jsonb_typeof(e->0) <> 'string' or jsonb_typeof(e->1) <> 'string'
                                or jsonb_typeof(e->2) <> 'number' or jsonb_typeof(e->3) <> 'string'
                             then true
                           when char_length(e->>0) not between 1 and 255 then true
                           when not public.workspace_network_ref_valid(e->>1) then true
                           when (e->>2) !~ '^[1-9][0-9]{0,17}$' then true
                           when (e->>2)::bigint > v_watermark then true
                           else (e->>3) not in ('active', 'paused', 'pending', 'exited') end)))
     or (select count(*) from (select distinct e->>0 as s, e->>1 as n from jsonb_array_elements(v_entries) e) d)
        <> jsonb_array_length(v_entries) then
    return 'malformed';
  end if;
  -- A workspace installation speaks for its own workspaces only.
  if exists (select 1 from jsonb_array_elements(v_entries) e
              where split_part(e->>1, ':', 1) <> p_source::text) then
    return 'foreign_workspace';
  end if;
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
  perform pg_advisory_xact_lock(hashtextextended('membership_snapshot:' || p_source, 2563));
  select * into v_mark from public.membership_snapshot_watermarks
   where source_installation_id = p_source for update;
  if v_mark.snapshot_id = v_snapshot
     or (v_mark.enrolment_epoch = v_epoch and v_mark.watermark > v_watermark) then
    return 'superseded';
  end if;
  -- Every page of one snapshot carries the same manifest.
  if exists (select 1 from public.membership_snapshot_pages s
              where s.source_installation_id = p_source and s.snapshot_id = v_snapshot
                and row(s.issuer, s.watermark, s.pages, s.entry_count, s.manifest_hash, s.enrolment_epoch)
                    is distinct from row(v_issuer, v_watermark, v_pages, v_count, v_hash, v_epoch)) then
    return 'snapshot_conflict';
  end if;
  select * into v_staged from public.membership_snapshot_pages
   where source_installation_id = p_source and snapshot_id = v_snapshot and page = v_page;
  if v_staged.page is not null then
    return (case when v_staged.entries = v_entries then 'duplicate' else 'snapshot_conflict' end);
  end if;
  insert into public.membership_snapshot_pages (source_installation_id, snapshot_id, page, pages,
    issuer, watermark, entry_count, manifest_hash, enrolment_epoch, asserted_at, valid_until,
    entries, event_id)
  values (p_source, v_snapshot, v_page, v_pages, v_issuer, v_watermark, v_count, v_hash, v_epoch,
    v_issued, v_until, v_entries, p_event);
  if (select count(*) from public.membership_snapshot_pages
       where source_installation_id = p_source and snapshot_id = v_snapshot) < v_pages then
    return 'staged';
  end if;
  -- Complete: verify the whole list against its manifest before anything moves.
  select coalesce(jsonb_agg(e), '[]'::jsonb) into v_all
    from public.membership_snapshot_pages s
   cross join lateral jsonb_array_elements(s.entries) e
   where s.source_installation_id = p_source and s.snapshot_id = v_snapshot;
  if jsonb_array_length(v_all) <> v_count
     or (select count(*) from (select distinct e->>0 as s, e->>1 as n from jsonb_array_elements(v_all) e) d)
        <> v_count
     or public.membership_snapshot_digest(v_all) <> v_hash then
    delete from public.membership_snapshot_pages
     where source_installation_id = p_source and snapshot_id = v_snapshot;
    return 'unverified';
  end if;
  if (select min(s.valid_until) from public.membership_snapshot_pages s
       where s.source_installation_id = p_source and s.snapshot_id = v_snapshot) + v_skew <= now() then
    delete from public.membership_snapshot_pages
     where source_installation_id = p_source and snapshot_id = v_snapshot;
    return 'expired_snapshot';
  end if;
  -- A live fact of this source, older than the cut and not listed, ended.
  with listed as (select e->>0 as subject, e->>1 as network_id from jsonb_array_elements(v_all) e)
  update public.membership_facts f
     set status = 'tombstone', revision = v_watermark, asserted_at = v_issued,
         valid_until = v_until, enrolment_epoch = v_epoch, event_id = p_event,
         received_at = now(), workspace_name = null
   where f.source_installation_id = p_source and f.issuer = v_issuer
     and f.status <> 'tombstone' and f.revision < v_watermark
     and not exists (select 1 from listed l
                      where l.subject = f.user_id::text and l.network_id = f.network_id);
  get diagnostics v_removed = row_count;
  insert into public.membership_snapshot_watermarks (source_installation_id, enrolment_epoch,
    watermark, snapshot_id, live_count, removed, completed_at)
  values (p_source, v_epoch, v_watermark, v_snapshot, v_count, v_removed, now())
  on conflict (source_installation_id) do update
     set enrolment_epoch = excluded.enrolment_epoch, watermark = excluded.watermark,
         snapshot_id = excluded.snapshot_id, live_count = excluded.live_count,
         removed = excluded.removed, completed_at = excluded.completed_at;
  delete from public.membership_snapshot_pages
   where source_installation_id = p_source
     and (snapshot_id = v_snapshot or watermark < v_watermark);
  return 'reconciled';
end;
$function$
