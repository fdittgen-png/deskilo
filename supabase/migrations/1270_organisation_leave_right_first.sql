-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function patched: its signature, its answers and who may call it are unchanged; two of its checks change places)
--
-- Taking a business out of its organisation asks who is calling before it looks at the organisation. An owner of the
-- head or of the business itself may do it, as before; everyone else gets the same refusal for every business, now with
-- the code of a missing right (DKN01), which the app already words.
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
  v_def text := pg_get_functiondef('public.remove_business_from_organisation(uuid)'::regprocedure);
begin
  -- the right, before the organisation is looked at
  v_def := pg_temp.anchor_replace(v_def, $o$  if v_org.id is null then
    raise exception 'this business is in no organisation'$o$, $n$  -- Who asks comes first: an owner of the head, or of the business itself. Anyone else gets one answer for every business.
  if not (public.organisation_owns(p_business) or public.organisation_owns(v_org.head_workspace_id)) then
    raise exception 'only an owner of this business may do this' using errcode = 'DKN01';
  end if;
  if v_org.id is null then
    raise exception 'this business is in no organisation'$n$);
  -- the same right, asked last until now
  v_def := pg_temp.anchor_replace(v_def, $o$  -- a house leaves by an owner of the head, or by an owner of the house
  if not (public.organisation_owns(v_org.head_workspace_id) or public.organisation_owns(p_business)) then
    raise exception 'only an owner of this business may do this' using errcode = '42501';
  end if;
$o$, '');
  if v_def is null then raise exception '1270: an anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

select public.set_deskilo_schema_version(1270);
