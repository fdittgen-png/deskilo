-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two internal functions, with the answers they had)
--
-- Whether a person of a file is here already is found as fast in a business whose tables have no statistics yet, or that
-- were emptied: right after the installation, or after a file was taken back. There the server expected one customer where
-- 250 stood. For each line of the file it read every customer and every member and compared each of them: a file of 250
-- lines, brought twice and taken back, took a minute. Now the index is asked whatever the statistics say, and of the members
-- only those it named are looked at.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

do $do$
declare v_p record; v_def text;
begin
  for v_p in select * from (values
    -- The names a list shows: each place is searched by itself first (offset 0). Without it the server reads a whole table in
    -- the order of its key, because the places are put together without doubles, and compares every record.
    ('same_person_hits(uuid,jsonb,text,uuid,jsonb,uuid[])',
     $p$select a\.id from public\.members a\s+(where v_people and a\.workspace_id::text = v_space and public\.person_compared_keys\(a\.managed_name, '', '', '', '', '', '', '', ''\) && v_names)$p$,
     $n$select a.id from (select a.id from public.members a \1 offset 0) a$n$),
    ('same_person_hits(uuid,jsonb,text,uuid,jsonb,uuid[])',
     $p$select b\.member_id from public\.billing_parties b\s+(where v_people and b\.workspace_id::text = v_space and public\.person_compared_keys\([^()]*\) && v_names)$p$,
     $n$select b.member_id from (select b.member_id from public.billing_parties b \1 offset 0) b$n$),
    -- Of the members only those that were found are asked whether they are somebody. Else the server may ask it of all of them
    -- first, for each line of a file.
    ('same_person_hits(uuid,jsonb,text,uuid,jsonb,uuid[])', $p$(join public\.members m on m\.id = d\.member_id)$p$,
     $n$\1 and m.id = any (array(select f.member_id from found f))$n$),
    -- the names of the lines and of the records are computed once, not again for each line
    ('take_on_written_alike(uuid,text,uuid[],uuid[])', $p$with entered as (\W+select r\.id)$p$, $n$with entered as materialized \1$n$),
    ('take_on_written_alike(uuid,text,uuid[],uuid[])', $p$held as (\W+select p\.member_id)$p$, $n$held as materialized \1$n$)
    ) v(fn, pattern, new) loop
    v_def := pg_temp.place_replace(pg_get_functiondef(('public.' || v_p.fn)::regprocedure), v_p.pattern, v_p.new);
    if v_def is null then raise exception '1482: the place in % is not there exactly once: %', v_p.fn, left(v_p.pattern, 60) using errcode = 'DKG11'; end if;
    execute v_def;
  end loop;
end
$do$;

-- A table that counts as empty looks as cheap to read whole as by its index, so the choice is not left to the estimate.
alter function public.same_person_hits(uuid, jsonb, text, uuid, jsonb, uuid[]) set enable_seqscan to off;

select public.set_deskilo_schema_version(1482);
