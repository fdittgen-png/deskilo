-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_append(p_workspace_id uuid, p_stream text, p_kind text, p_ref_id uuid, p_body jsonb)
 RETURNS counter_journal_entries
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_last public.counter_journal_entries;
  v_position bigint;
  v_previous text;
  v_body text := p_body::text;
  v_row public.counter_journal_entries;
begin
  perform pg_advisory_xact_lock(hashtextextended('counter_journal:' || p_workspace_id::text || ':' || p_stream, 0));
  select * into v_last from public.counter_journal_entries e
   where e.workspace_id = p_workspace_id and e.stream = p_stream order by e.position desc limit 1;
  v_position := coalesce(v_last.position, 0) + 1;
  v_previous := coalesce(v_last.hash, repeat('0', 64));
  insert into public.counter_journal_entries (workspace_id, stream, position, kind, ref_id, body, previous_hash, hash)
  values (p_workspace_id, p_stream, v_position, p_kind, p_ref_id, v_body, v_previous,
          public.counter_journal_hash(v_position, v_previous, p_kind, v_body))
  returning * into v_row;
  return v_row;
end;
$function$
