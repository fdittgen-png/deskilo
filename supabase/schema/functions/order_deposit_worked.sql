-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_worked(p_order customer_orders, p_amount bigint, p_actor_id uuid, p_day date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_invoice uuid;
  v_vat bigint;
  v_currency text;
  v_message text;
  v_detail text;
begin
  if not public.order_deposit_applies(p_order) then
    return jsonb_strip_nulls(jsonb_build_object('state', 'none', 'amount_minor', p_amount, 'vat_minor', 0, 'missing', '[]'::jsonb,
      'reason', public.order_deposit_none_reason(p_order.workspace_id, coalesce(p_day, public.workspace_today(p_order.workspace_id)))));
  end if;
  select * into v_actor from public.members m where m.id = p_actor_id;
  begin
    v_invoice := public.order_deposit_issue(p_order, v_actor, p_amount, null, p_day);
    select i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l), i.currency into v_vat, v_currency from public.invoices i where i.id = v_invoice;
    raise exception using message = 'order deposit dry run', errcode = 'DKI02';
  exception
    when sqlstate 'DKI02' then
      -- the issuer refuses with this code too: only the one raised here is the end of the dry run
      get stacked diagnostics v_message = message_text;
      if v_message <> 'order deposit dry run' then raise; end if;
    when sqlstate 'DKI01' then
      get stacked diagnostics v_message = message_text, v_detail = pg_exception_detail;
      if v_message <> 'invoice_essentials_missing' then raise; end if;
      return jsonb_build_object('state', 'missing', 'amount_minor', p_amount, 'vat_minor', 0, 'missing', to_jsonb(string_to_array(v_detail, ',')));
  end;
  return jsonb_build_object('state', 'made', 'amount_minor', p_amount, 'vat_minor', v_vat, 'currency', v_currency, 'missing', '[]'::jsonb);
end
$function$
