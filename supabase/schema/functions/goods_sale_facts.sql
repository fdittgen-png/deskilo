-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_sale_facts(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_seller text, p_sale jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'union', public.goods_free_mention(p_seller, 'union', x.today) is not null,
    'export', public.goods_free_mention(p_seller, 'export', x.today) is not null,
    'on', x.today, 'regime', x.vat_regime, 'capacity', public.invoice_legal_snapshot(p_workspace_id, p_subject, '{}'::jsonb) ->> 'buyer_capacity',
    'vat_id', x.number, 'sender', public.goods_way_sender(p_header), 'deposit', coalesce((p_sale ->> 'deposit')::boolean, false),
    'checked_on', x.day, 'consultation', coalesce(x.c ->> 'consultation', ''),
    'check', case
      when x.c is null then 'none'
      when x.c ->> 'status' = 'unavailable' then 'no_answer'
      when x.c ->> 'status' <> 'valid' then 'invalid'
      when coalesce((p_sale ->> 'on_day')::boolean, false) and x.day <> x.today then 'old'
      when public.member_vies_verified(p_subject, x.number) then 'valid' else 'old' end)
    from (select y.*, c.c, ((c.c ->> 'checked_at')::timestamptz at time zone y.tz)::date as day from (select w.vat_regime, coalesce(nullif(w.timezone, ''), 'UTC') tz, public.workspace_today(w.id) today,
                 btrim(coalesce(p_sale ->> 'vat_id', public.standalone_invoice_buyer(p_workspace_id, p_subject) ->> 'vat_id', '')) number
            from public.workspaces w where w.id = p_workspace_id) y
          cross join lateral (select public.customer_vat_check(p_subject, y.number) c) c) x;
$function$
