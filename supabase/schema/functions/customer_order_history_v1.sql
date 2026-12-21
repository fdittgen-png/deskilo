-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_history_v1(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  return coalesce((
    select jsonb_agg(
             jsonb_build_object('kind', e.kind, 'at', e.at, 'member_id', e.member_id,
               'actor', (select coalesce(nullif(btrim(public.profile_person_name(p)), ''), nullif(btrim(p.display_name), ''))
                           from public.members m join public.profiles p on p.id = m.user_id
                          where m.id = e.member_id and m.workspace_id = p_workspace_id))
             || jsonb_strip_nulls(jsonb_build_object('revision', e.revision, 'reason', e.reason,
                  'delivery_id', e.delivery_id, 'invoice_id', e.invoice_id, 'invoice_number', e.invoice_number))
             -- Rows a single transaction writes share one instant; the rank keeps the story's own order among them:
             -- an amendment before its confirmation, a delivery and the invoicing after the confirmation they follow.
             order by e.at, e.rank, e.delivery_id)
      from (
        -- the creation and an amendment are stamped with the account that wrote the row: its member here
        select 'created' as kind, v_o.created_datetime as at, 0 as rank,
               (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = v_o.created_by_user limit 1) as member_id,
               1 as revision, null::text as reason, null::uuid as delivery_id, null::uuid as invoice_id,
               null::text as invoice_number
        union all
        select 'amended', r.created_datetime, 2 * r.revision - 1,
               (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = r.created_by_user limit 1),
               r.revision, null, null, null, null
          from public.customer_order_revisions r where r.order_id = v_o.id and r.revision > 1
        union all
        select 'confirmed', r.confirmed_at, 2 * r.revision, r.confirmed_by_member_id, r.revision, null, null, null, null
          from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'confirmed'
        union all
        select 'delivered', d.delivered_at, 1000000, d.delivered_by_member_id, null, null, d.id, null, null
          from public.goods_deliveries d
         where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id
        union all
        select 'invoiced', i.invoiced_at, 2000000, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
          from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
         where i.order_id = v_o.id
        union all
        -- a cancelled order is written by nothing after its cancellation, so the account that last wrote it cancelled it
        select 'cancelled', v_o.cancelled_at, 3000000,
               (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = v_o.modified_by_user limit 1),
               null, v_o.cancel_reason, null, null, null
         where v_o.cancelled_at is not null
      ) e), '[]'::jsonb);
end;
$function$
