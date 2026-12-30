-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.void_invoice(p_invoice_id uuid, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then
    -- an unknown invoice is answered by the same actor check a foreign one meets, word for word and code for code:
    -- the answer never tells whether an invoice exists (314)
    v_actor := public.issuing_member(null);
  end if;
  v_actor := public.issuing_member(v_invoice.workspace_id);
  -- the pair of an order shared with a linked business comes before everything else that is held
  perform public.interworkspace_hold_source(v_invoice.workspace_id, 'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));
  perform pg_advisory_xact_lock(hashtext(v_invoice.workspace_id::text));
  select * into v_invoice from public.invoices where id = p_invoice_id for update;
  if exists (select 1 from public.invoice_matches
              where invoice_id = p_invoice_id) then
    raise exception 'invoice is matched' using errcode = 'DKI04';
  end if;
  if v_invoice.settled_by_invoice_id is not null then
    raise exception 'invoice is settled' using errcode = 'DKI04', detail = '{"reason": "settled"}';
  end if;
  if v_invoice.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  -- #4558: a credited invoice is corrected by its credit notes, never marked erroneous beside them. The invoice's row
  -- is taken first, as issuing a credit note takes it: a credit note issued meanwhile is seen once it is committed.
  perform 1 from public.invoices where id = p_invoice_id for update;
  if coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)) is not null then
    raise exception 'an invoice takes this deposit off' using errcode = 'DKI04', detail = jsonb_build_object('reason', 'deposit_deducted',
      'number', coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)))::text;
  end if;
  if exists (select 1 from public.invoices c
              where c.workspace_id = v_invoice.workspace_id and c.credit_of_invoice_id = p_invoice_id
                and c.voided_at is null) then
    raise exception 'invoice is credited' using errcode = 'DKI04', detail = '{"reason": "credited"}';
  end if;
  if v_invoice.credit_of_invoice_id is not null and p_goods is not null then
    -- the goods a credit note brought in: out again, or here and open on their delivery
    perform public.credit_note_goods_settle(v_invoice.workspace_id, v_actor.id, p_invoice_id, p_goods);
  else
    perform public.invoice_goods_answers_check(v_invoice.workspace_id, p_invoice_id, p_goods);
  end if;
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;
  update public.invoices
     set voided_at = public.business_now(v_invoice.workspace_id), voided_by_name = v_actor_name
   where id = p_invoice_id;
  if v_invoice.kind = 'settlement' then
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = p_invoice_id;
  end if;
  -- the goods it sold come back to the place they left; where a person said which line's goods the customer keeps, those stay out
  perform public.invoice_goods_return(v_invoice.workspace_id, v_actor.id, p_invoice_id, case when p_goods is not null then
    array(select g ->> 'line_id' from jsonb_array_elements(p_goods) g where g ->> 'goods' = 'back') end);
  if v_invoice.credit_of_invoice_id is not null and p_goods is not null
     or exists (select 1 from public.stock_reversals r where r.workspace_id = v_invoice.workspace_id and r.goods_again
       and r.source_movement_id in (select o.movement_id
         from public.invoice_goods_out(v_invoice.workspace_id, coalesce(v_invoice.credit_of_invoice_id, p_invoice_id)) o)) then
    perform public.interworkspace_tell_source(v_invoice.workspace_id, 'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));
  end if;
end;
$function$
