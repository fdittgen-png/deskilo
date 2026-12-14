-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_quantity_scale_repair()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  v_rounded integer := 0;
begin
  for r in
    select l.id, l.workspace_id, l.order_id, l.line_no, l.received_quantity, l.rejected_quantity
      from public.purchase_order_lines l
     where scale(l.received_quantity) > 6 or scale(l.rejected_quantity) > 6
     order by l.order_id, l.line_no
       for update
  loop
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'purchase_quantity_rounded', 'schema upgrade',
            jsonb_build_object('workspace_id', r.workspace_id, 'order_id', r.order_id, 'line_no', r.line_no,
              'received_before', r.received_quantity::text, 'rejected_before', r.rejected_quantity::text,
              'received_after', (case when scale(r.received_quantity) > 6 then round(r.received_quantity, 6)
                                      else r.received_quantity end)::text,
              'rejected_after', (case when scale(r.rejected_quantity) > 6 then round(r.rejected_quantity, 6)
                                      else r.rejected_quantity end)::text));
    update public.purchase_order_lines
       set received_quantity = case when scale(received_quantity) > 6 then round(received_quantity, 6)
                                    else received_quantity end,
           rejected_quantity = case when scale(rejected_quantity) > 6 then round(rejected_quantity, 6)
                                    else rejected_quantity end
     where id = r.id;
    v_rounded := v_rounded + 1;
  end loop;
  for r in
    select o.id, o.workspace_id
      from public.purchase_orders o
     where o.state = 'partly_received'
       and not exists (select 1 from public.purchase_order_lines l
                        where l.order_id = o.id and l.received_quantity + l.rejected_quantity < l.quantity)
     order by o.id
       for update
  loop
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'purchase_order_completed', 'schema upgrade',
            jsonb_build_object('workspace_id', r.workspace_id, 'order_id', r.id,
              'reason', 'every line arrived or was rejected in full'));
    update public.purchase_orders set state = 'received', revision = revision + 1 where id = r.id;
  end loop;
  return v_rounded;
end;
$function$
