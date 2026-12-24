-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.amend_customer_order_v1(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_last public.customer_order_revisions;
  v_new public.customer_order_revisions;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is amended' using errcode = 'DKQ03';
  end if;
  if v_o.closed_at is not null then
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft') then
    raise exception 'an amendment is already open' using errcode = 'DKQ03';
  end if;
  select * into v_last from public.customer_order_revisions r
   where r.order_id = v_o.id order by r.revision desc limit 1;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id, header)
  values (v_o.id, v_o.workspace_id, v_last.revision + 1, v_last.ordered_on, v_last.requested_on,
          v_last.buyer_reference, v_last.notes, v_last.frozen -> 'lines_input', v_last.payment_term_profile_id,
          v_last.header || jsonb_build_object('currency', public.customer_order_revision_currency(v_last)))
  returning * into v_new;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_new.revision, 'version', v_new.draft_version);
end
$function$
