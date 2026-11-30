-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_snapshot_issue()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_issuer text;
  v_home record;
  v_every interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int);
  v_until timestamptz := now() + make_interval(secs =>
    (public.setting_value(null, 'identity.status_assertion_lifetime_seconds') #>> '{}')::int);
  v_snapshot uuid := gen_random_uuid();
  v_watermark bigint;
  v_entries jsonb;
  v_count int;
  v_hash text;
  v_chunks jsonb[];
  v_pages int;
  v_event uuid;
begin
  select issuer into v_issuer from public.identity_authority where kind = 'oidc';
  if v_issuer is null then
    return jsonb_build_object('issued', 0, 'authority', 'native');
  end if;
  select * into v_home from public.membership_fact_home();
  if v_home.home_installation_id is null then
    return jsonb_build_object('issued', 0, 'home', 'none');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('membership_snapshot_issue', 2563));
  if exists (select 1 from public.membership_snapshot_outbox o
              where o.target_installation_id = v_home.home_installation_id
                and o.asserted_at > now() - v_every) then
    return jsonb_build_object('issued', 0, 'due', false);
  end if;
  -- Waits for every writer of the high-water: after this, each revision
  -- already taken is committed, and each new one is above the watermark.
  lock table public.membership_fact_state in share mode;
  select coalesce(max(s.revision), 0) into v_watermark
    from public.membership_fact_state s where s.issuer = v_issuer;
  select coalesce(jsonb_agg(jsonb_build_array(s.subject, s.network_id, s.revision, s.status)
                            order by s.subject collate "C", s.network_id collate "C"), '[]'::jsonb),
         count(*)::int
    into v_entries, v_count
    from public.membership_fact_state s
   where s.issuer = v_issuer and s.status <> 'tombstone';
  v_hash := public.membership_snapshot_digest(v_entries);
  -- Pages of about 12 000 bytes of entries: one entry is a few hundred bytes
  -- at most, so a page with its manifest stays under the inbox's 16 384.
  select array_agg(p.entries order by p.ix) into v_chunks
    from (select c.start / 12000 as ix, jsonb_agg(c.e order by c.n) as entries
            from (select x.e, x.n,
                         sum(octet_length(x.e::text)) over (order by x.n) - octet_length(x.e::text) as start
                    from jsonb_array_elements(v_entries) with ordinality x(e, n)) c
           group by c.start / 12000) p;
  v_chunks := coalesce(v_chunks, array['[]'::jsonb]);
  v_pages := array_length(v_chunks, 1);
  for i in 1 .. v_pages loop
    v_event := gen_random_uuid();
    insert into public.membership_snapshot_outbox (event_id, target_installation_id, snapshot_id,
      page, pages, watermark, entry_count, manifest_hash, asserted_at, valid_until, body)
    values (v_event, v_home.home_installation_id, v_snapshot, i, v_pages, v_watermark, v_count,
      v_hash, now(), v_until,
      jsonb_build_object('protocol', 1, 'kind', 'membership_snapshot', 'event_id', v_event,
        'source_installation_id', public.installation_id(),
        'target_installation_id', v_home.home_installation_id, 'issuer', v_issuer,
        'snapshot_id', v_snapshot, 'watermark', v_watermark, 'page', i, 'pages', v_pages,
        'count', v_count, 'hash', v_hash, 'asserted_at', now(), 'valid_until', v_until,
        'entries', v_chunks[i]));
  end loop;
  return jsonb_build_object('issued', v_pages, 'snapshot_id', v_snapshot,
    'watermark', v_watermark, 'count', v_count);
end;
$function$
