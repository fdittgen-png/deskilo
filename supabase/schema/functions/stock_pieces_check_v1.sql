-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_pieces_check_v1(p_workspace_id uuid, p_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l record;
  d record;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the stock' using errcode = 'DKN01';
  end if;
  for l in select x.id, x.code from public.stock_locations x
            where x.workspace_id = p_workspace_id and not public.stock_place_is_virtual(x.id) order by x.code loop
    for d in select * from public.stock_pieces_difference(p_workspace_id, p_item_id, l.id) loop
      v_out := v_out || jsonb_build_array(jsonb_build_object('place_id', l.id, 'place', l.code, 'variant_id', d.variant_id,
                 'lot_id', d.lot_id, 'ledger', d.ledger, 'pieces', d.pieces));
    end loop;
  end loop;
  return v_out;
end;
$function$
