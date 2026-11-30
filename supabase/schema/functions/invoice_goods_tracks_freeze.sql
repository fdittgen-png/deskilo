-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_tracks_freeze(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  v_tracks jsonb;
  v_count integer := 0;
begin
  for r in
    select m.invoice_line_id::text line_id, array_agg(m.id order by m.created_datetime, m.id) movements
      from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.invoice_id = p_invoice_id
       and m.reason = 'sale' and m.invoice_line_id is not null
     group by m.invoice_line_id
  loop
    v_tracks := public.stock_tracks_of(p_workspace_id, r.movements);
    continue when jsonb_array_length(v_tracks) = 0;
    insert into public.invoice_line_tracks (workspace_id, invoice_id, line_id, tracks)
    values (p_workspace_id, p_invoice_id, r.line_id, v_tracks)
    on conflict (invoice_id, line_id) do nothing;
    v_count := v_count + 1;
  end loop;
  return v_count;
end
$function$
