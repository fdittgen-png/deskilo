-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_archive_v1(p_workspace_id uuid, p_close_entry_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_close public.counter_journal_entries;
  v_body jsonb;
  v_tz text;
  v_streams jsonb;
  v_proof_from bigint;
begin
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'not_allowed'));
  end if;
  select * into v_close from public.counter_journal_entries e
   where e.workspace_id = p_workspace_id and e.id = p_close_entry_id and e.kind in ('month_close', 'year_close');
  if v_close.id is null then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'not_a_close'));
  end if;
  v_body := v_close.body::jsonb;
  -- a close states its bounds; one sealed before they were stated is read from its dates the same way, never re-signed
  v_streams := v_body -> 'streams';
  if v_streams is null then
    select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
    v_streams := public.counter_journal_bounds(p_workspace_id, (v_body ->> 'from')::date::timestamp at time zone v_tz,
                                               (v_body ->> 'to')::date::timestamp at time zone v_tz);
  end if;
  -- the close's stream goes on from the period's end to the close: those entries are proof only
  v_proof_from := coalesce((v_streams #>> array[v_close.stream, 'end', 'position'])::bigint, 0);
  return jsonb_build_object(
    'format', 2,
    'period', v_body ->> 'period',
    'kind', v_close.kind,
    'close', jsonb_build_object('stream', v_close.stream, 'position', v_close.position, 'hash', v_close.hash),
    'streams', v_streams,
    'states_bounds', v_body ? 'streams',
    'public_key', (select k.public_key from public.counter_journal_keys k where k.workspace_id = p_workspace_id and k.retired_at is null),
    'keys', (select coalesce(jsonb_agg(jsonb_build_object('key_id', k.id, 'version', k.version, 'public_key', k.public_key,
                                       'fingerprint', k.fingerprint, 'created_at', k.created_at, 'retired_at', k.retired_at)
                                       order by k.version), '[]'::jsonb)
               from (select x.*, row_number() over (order by x.created_at, x.id) version from public.counter_journal_keys x
                      where x.workspace_id = p_workspace_id) k),
    'starts_at', (select coalesce(jsonb_object_agg(b.key, b.value -> 'start'), '{}'::jsonb) from jsonb_each(v_streams) b
                   where (b.value #>> '{start,position}')::bigint > 0
                     and ((b.value #>> '{end,position}')::bigint > (b.value #>> '{start,position}')::bigint or b.key = v_close.stream)),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('stream', e.stream, 'position', e.position, 'kind', e.kind,
                                 'body', e.body, 'previous_hash', e.previous_hash, 'hash', e.hash, 'signature', e.signature,
                                 'signature_algo', e.signature_algo, 'key_id', e.key_id,
                                 'proof', e.stream = v_close.stream and e.position > v_proof_from and e.id <> v_close.id)
                                 order by e.stream, e.position), '[]'::jsonb)
                  from public.counter_journal_entries e
                  left join jsonb_each(v_streams) b on b.key = e.stream
                 where e.workspace_id = p_workspace_id
                   and ((e.position > (b.value #>> '{start,position}')::bigint and e.position <= (b.value #>> '{end,position}')::bigint)
                     or (e.stream = v_close.stream and e.position > v_proof_from and e.position <= v_close.position))));
end;
$function$
