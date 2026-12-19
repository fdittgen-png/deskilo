-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (create_workspace patched at one asserted anchor; its signature and grants unchanged. An app of the last release
-- creates a workspace as before; asked for a currency already withdrawn on the new workspace's day, it is refused with
-- DKR04, which that app does not know by name and shows as its generic failure: nothing was created.)
--
-- #5287 -- a new workspace is not created in a currency already withdrawn (owner decision on #5174, 19 Dec). After the
-- workspace row is written, its own day (workspace_today: the time zone it was given, not the server's clock) is held
-- against currency_reference.withdrawn_on (0993, the day the currency stopped being legal tender): withdrawn on or
-- before that day, the creation is refused with DKR04, its detail naming the currency and the day, and the whole
-- creation rolls back (the row, the twin, the founder rows, create_workspace_once's request claim). The day before the
-- withdrawal the currency is still accepted. A currency the reference does not hold is left as before (the workspace's
-- own trigger refuses it, DKX08). create_workspace_once and a new house reach this check through create_workspace. An
-- existing workspace keeps the currency it stores: nothing is converted, and its settings are not touched here.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then
    return replace(p_def, p_old, p_new);
  end if;
  if position(p_old in p_def) > 0 then
    return null;
  end if;
  -- the hosted body and the replay from empty may wrap lines differently: every whitespace run is whitespace
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'));
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.create_workspace(text, text, text, text, text, boolean, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  returning id into ws_id;$o$,
    $n$  returning id into ws_id;
  -- #5287: a currency withdrawn on or before the new workspace's own day is refused; the creation rolls back.
  perform public.refuse('DKR04', jsonb_build_object('currency', c.code, 'withdrawn_on', c.withdrawn_on),
      format('the currency %s was withdrawn on %s', c.code, c.withdrawn_on))
     from public.currency_reference c
    where c.code = upper(p_currency_code)
      and c.withdrawn_on <= public.workspace_today(ws_id);$n$);
  if v_def is null then
    raise exception '#5287: the workspace insert of create_workspace is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1218);
