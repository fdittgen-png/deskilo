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
  select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  return jsonb_build_object(
    'period', v_body ->> 'period',
    'public_key', (select k.public_key from public.counter_journal_keys k where k.workspace_id = p_workspace_id and k.retired_at is null),
    'starts_at', (select coalesce(jsonb_object_agg(f.stream, jsonb_build_object('position', f.position - 1, 'hash', f.previous_hash)), '{}'::jsonb)
                    from (select distinct on (e.stream) e.stream, e.position, e.previous_hash from public.counter_journal_entries e
                           where e.workspace_id = p_workspace_id and (e.occurred_at at time zone v_tz)::date >= (v_body ->> 'from')::date
                             and ((e.occurred_at at time zone v_tz)::date < (v_body ->> 'to')::date or e.id = v_close.id)
                             and (e.stream <> 'business' or e.position <= v_close.position)
                           order by e.stream, e.position) f
                   where f.position > 1),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('stream', e.stream, 'position', e.position, 'kind', e.kind,
                                 'body', e.body, 'previous_hash', e.previous_hash, 'hash', e.hash, 'signature', e.signature,
                                 'signature_algo', e.signature_algo) order by e.stream, e.position), '[]'::jsonb)
                  from public.counter_journal_entries e
                 where e.workspace_id = p_workspace_id and (e.occurred_at at time zone v_tz)::date >= (v_body ->> 'from')::date
                   and ((e.occurred_at at time zone v_tz)::date < (v_body ->> 'to')::date or e.id = v_close.id)
                   and (e.stream <> 'business' or e.position <= v_close.position)));
end;
$function$
