-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function and one new key in an entry; an app of the last release shows the plain line of a changed membership)
--
-- A planned pause is told to the member when it is planned. Where it ends before its first day, because it is called off or
-- because it cannot apply on that day, the member reads that too, once; where its request still waits, the request is taken back and is that line. A pause whose planning nobody was told of, one that
-- was declined (its request says so) and the plans of somebody who leaves (their leaving is told) write nothing.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end
$fn$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- Tells the member that the planned pause does not come to which the change [p_change_id] belongs, its first or its last day.
-- The entry names no status, as none changed. Nothing where the pause began, was not told or was called off in an entry before.
create or replace function public.tell_pause_called_off(p_change_id uuid, p_actor uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_c public.member_term_changes;
begin
  select p.* into v_c from public.member_term_changes c
    join public.member_term_changes p on p.id = c.id or p.group_id = c.group_id
   where c.id = p_change_id and p.kind = 'status' and p.to_status = 'paused';
  if v_c.event_id is null or v_c.state not in ('cancelled', 'refused') then return; end if;
  if exists (select 1 from public.members m where m.id = v_c.member_id and m.status in ('exited', 'tombstone')) then return; end if;
  -- a request that still waits is taken back with the pause: nobody decides on it any more, and it is the entry the member reads
  update public.events e
     set status = 'withdrawn', decided_at = public.business_now(e.workspace_id),
         payload = e.payload || jsonb_build_object('called_off', true, 'withdrawn_by', p_actor, 'effective_on', v_c.due_on)
   where e.id = v_c.event_id and e.status = 'pending';
  if found then return; end if;
  if exists (select 1 from public.events e
              where e.subject_member_id = v_c.member_id and e.type = 'member_status_change'
                and e.payload ->> 'change_id' = v_c.id::text and e.payload ? 'called_off') then return; end if;
  perform public.record_applied_event(v_c.workspace_id, 'member_status_change',
    -- whoever calls it off, else whoever planned it; the member, when that person is gone
    coalesce(p_actor, v_c.requested_by, v_c.member_id), v_c.member_id,
    jsonb_build_object('member_id', v_c.member_id, 'change_id', v_c.id, 'called_off', true, 'effective_on', v_c.due_on));
end;
$fn$;
revoke execute on function public.tell_pause_called_off(uuid, uuid) from public, anon, authenticated;

do $patch$
declare
  v_def text;
begin
  -- called off by whoever manages the members
  v_def := pg_temp.place_replace(pg_get_functiondef('public.cancel_member_term_change(uuid)'::regprocedure),
    $p$(get\s+diagnostics\s+v_n\s*=\s*row_count;)(\s+return\s+v_n;)$p$,
    $n$\1
  perform public.tell_pause_called_off(p_change_id, (public.my_active_member(v_c.workspace_id)).id);\2$n$);
  if v_def is null then raise exception 'cancel_member_term_change: its end was not found' using errcode = 'DKN02'; end if;
  execute v_def;

  -- refused on its first day by the rules of a pause
  v_def := pg_temp.place_replace(pg_get_functiondef('public.apply_member_term_change(uuid)'::regprocedure),
    $p$(and\s+state\s+in\s+\('pending',\s*'scheduled'\);\s+end\s+if;)(\s+return\s+'refused';)$p$,
    $n$\1
    perform public.tell_pause_called_off(p_change_id, null);\2$n$);
  if v_def is null then raise exception 'apply_member_term_change: its refusal was not found' using errcode = 'DKN02'; end if;
  execute v_def;

  -- refused on its first day because applying it failed: an entry that fails as well holds up nobody else's changes
  v_def := pg_temp.place_replace(pg_get_functiondef('public.apply_due_member_term_changes(uuid)'::regprocedure),
    $p$(where\s+id\s*=\s*v_c\.id\s+and\s+state\s*=\s*'scheduled';)(\s+v_state\s*:=\s*'refused';)$p$,
    $n$\1
      begin
        perform public.tell_pause_called_off(v_c.id, null);
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        raise log 'the pause % was refused and its entry not written (%)', v_c.id, sqlstate;
      end;\2$n$);
  if v_def is null then raise exception 'apply_due_member_term_changes: its refusal was not found' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1611);
