-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_aside_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid, p_reason text, p_drop_drafts boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_kept jsonb;
  v_draft uuid;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  -- the order first, as invoicing it and asking a deposit take its row before the quote's
  perform 1 from public.customer_orders o
    where o.workspace_id = p_workspace_id and o.origin_quote_id = p_quote_id order by o.id for update;
  -- the quote row is the lock an order, an invoice, a deposit, a delivery and a service from it take as well
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then perform public.refuse('DKQ01', null, 'unknown quote'); end if;
  if v_q.set_aside_at is not null then
    return jsonb_build_object('quote_id', v_q.id, 'status', v_q.status, 'at', v_q.set_aside_at, 'reason', v_q.set_aside_reason,
                              'replayed', true);
  end if;
  if v_q.status not in ('accepted', 'converted') then
    perform public.refuse('DKQ03', null, 'only an accepted quote is set aside');
  end if;
  if char_length(v_reason) not between 1 and 500 then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'reason'), 'a reason of at most 500 characters is needed');
  end if;
  v_kept := public.customer_quote_kept_by(v_q);
  if v_kept ->> 'reason' = 'draft' and p_drop_drafts is true then
    for v_draft in select d.id from public.standalone_invoice_drafts d
                    where (d.origin_quote_id = v_q.id or d.deposit_quote_id = v_q.id) and d.status = 'draft' for update loop
      perform set_config('deskilo.quote_conversion', v_draft::text, true);
      delete from public.standalone_invoice_drafts d where d.id = v_draft;
    end loop;
    perform set_config('deskilo.quote_conversion', '', true);
    v_kept := null;
  end if;
  if v_kept is not null then
    perform public.refuse('DKQ26', v_kept, 'something made from this quote still stands');
  end if;
  update public.customer_quotes
     set status = 'cancelled', set_aside_at = public.business_now(p_workspace_id), set_aside_reason = v_reason,
         set_aside_by_member_id = v_actor.id
   where id = v_q.id returning * into v_q;
  return jsonb_build_object('quote_id', v_q.id, 'status', v_q.status, 'at', v_q.set_aside_at, 'reason', v_q.set_aside_reason,
                            'replayed', false);
end
$function$
