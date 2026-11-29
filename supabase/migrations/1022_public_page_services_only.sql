-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (public_workspace_offer patched at one asserted anchor of its live definition; every published card refreshed)
--
-- #4547 -- the public page, the Discover card and the search by service carry the business's public services, never its
-- products: an item whose stock is managed (services.stockable) is a product, listed under Stock, and stays off the page
-- whatever its public switch says. Nothing is stored: the item's stock management decides.

create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1022: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.public_workspace_offer(uuid)'::regprocedure);
begin
  if position('not sv.stockable' in v_def) = 0 then
    v_def := pg_temp.anchor_once(v_def, 'where sv.workspace_id = p_workspace and sv.active and sv.is_public',
      'where sv.workspace_id = p_workspace and sv.active and sv.is_public and not sv.stockable', 'the public services');
    execute v_def;
  end if;
end
$patch$;
revoke execute on function public.public_workspace_offer(uuid) from public, anon, authenticated;

-- every published card carries its services again
do $refresh$
declare v_id uuid;
begin
  for v_id in select workspace_id from public.public_workspace_cards loop
    perform public.refresh_public_workspace_card(v_id);
  end loop;
end;
$refresh$;

select public.set_deskilo_schema_version(1022);
