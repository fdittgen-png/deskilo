-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function answers off where it was asked nothing: signature, rights and every other answer are unchanged)
--
-- A feature check that is asked without a feature key answers off, like a check of an unknown key. It answered on: the
-- walk from the feature to its parents had nothing to walk. No caller asks without a key today.
-- What an app of the last release does after the change: the same as before.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.feature_effective_in(jsonb, text)'::regprocedure);
  if position('if p_key is null then' in v_def) = 0 then
    v_def := pg_temp.anchor_replace(v_def, $o$begin
  while v_key is not null loop
$o$, $n$begin
  -- no key names no feature: off, like an unknown one
  if p_key is null then
    return false;
  end if;
  while v_key is not null loop
$n$);
    if v_def is null then raise exception 'the anchor of feature_effective_in is not found exactly once' using errcode = 'P0001'; end if;
    execute v_def;
  end if;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1291);
