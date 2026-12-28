-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_check(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r record;
  v_why text;
begin
  for r in select distinct on (gl.id) gl as part, gl.id, d.source_kind, d.source_id
             from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id)
             left join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = s.movement_id
             left join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
             left join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
            order by gl.id loop
    if r.id is null then
      raise exception 'only goods that left on a delivery are sent again' using errcode = 'DKG18', detail = 'again';
    end if;
    v_why := public.goods_again_closed(p_workspace_id, r.source_kind, r.source_id);
    if v_why is not null then
      raise exception 'nothing more is delivered on this document: its goods are not sent again, nor back with the customer' using errcode = 'DKQ16', detail = v_why;
    end if;
    if p_kind = 'customer' and public.goods_delivery_line_again(r.part) not in (0, (r.part).quantity)
       and exists (select 1 from jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, r.source_kind, r.source_id)) x
                    where x #>> '{commercial,line_id}' = (r.part).line_id::text and jsonb_typeof(x #> '{stock,units}') = 'array') then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = (r.part).line_id::text;
    end if;
  end loop;
end;
$function$
