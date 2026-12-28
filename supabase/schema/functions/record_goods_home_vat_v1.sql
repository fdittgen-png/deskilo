-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_goods_home_vat_v1(p_workspace_id uuid, p_kind text, p_document_id uuid, p_from text, p_to text, p_sender text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members := public.issuing_member(p_workspace_id);
  v_quote uuid; v_order uuid; v_subject uuid; v_status text;
  v_header jsonb; v_lines jsonb; v_answer jsonb;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if p_kind = 'quote' then
    select q.id, q.subject_member_id, q.status into v_quote, v_subject, v_status from public.customer_quotes q
     where q.id = p_document_id and q.workspace_id = p_workspace_id for update;
    select r.header, r.lines into v_header, v_lines from public.customer_quote_revisions r
     where r.quote_id = v_quote order by r.revision desc limit 1;
  elsif p_kind = 'order' then
    select o.id, o.subject_member_id, o.status into v_order, v_subject, v_status from public.customer_orders o
     where o.id = p_document_id and o.workspace_id = p_workspace_id for update;
    select r.header, r.lines into v_header, v_lines from public.customer_order_revisions r
     where r.order_id = v_order order by r.revision desc limit 1;
  end if;
  if v_subject is null then raise exception 'unknown document' using errcode = 'DKQ01'; end if;
  if v_status not in ('draft', 'sent', 'accepted', 'confirmed') then
    raise exception 'this document is no longer invoiced' using errcode = 'DKQ03';
  end if;
  if p_sender is null or p_sender not in ('business', 'customer', 'carrier_business', 'carrier_customer') then
    raise exception 'say who sends the goods' using errcode = 'DKQ24', detail = 'sender';
  end if;
  if char_length(v_reason) not between 3 and 500 then
    raise exception 'say in a few words why the home VAT is right' using errcode = 'DKQ24', detail = 'reason';
  end if;
  v_answer := public.document_goods_abroad(p_workspace_id, v_subject, v_header, v_lines, v_quote, v_order);
  if not coalesce(v_answer -> 'lines' @> jsonb_build_array(jsonb_build_object('from', p_from, 'to', p_to)), false) then
    raise exception 'no goods of this document go that way' using errcode = 'DKQ24', detail = 'way';
  end if;
  if not v_answer -> 'said' @> jsonb_build_array(jsonb_build_object('from', p_from, 'to', p_to, 'sender', p_sender, 'reason', v_reason)) then
    insert into public.goods_home_vat_records (workspace_id, quote_id, order_id, country_from, country_to, sender, reason,
                                               recorded_by_member_id, recorded_on)
    values (p_workspace_id, v_quote, v_order, p_from, p_to, p_sender, v_reason, v_actor.id, public.workspace_today(p_workspace_id));
  end if;
  return public.document_goods_abroad(p_workspace_id, v_subject, v_header, v_lines, v_quote, v_order);
end
$function$
