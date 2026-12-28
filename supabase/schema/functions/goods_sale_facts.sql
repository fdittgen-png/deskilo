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
    'checked_on', (x.vies_checked_at at time zone x.tz)::date, 'consultation', coalesce(x.vies_consultation, ''),
    'check', case
      when x.vies_status is null or public.vies_vat_parts(x.vies_vat_id, '') <> public.vies_vat_parts(x.number, '') then 'none'
      when x.vies_status = 'unavailable' then 'no_answer'
      when x.vies_status <> 'valid' then 'invalid'
      when coalesce((p_sale ->> 'on_day')::boolean, false) and (x.vies_checked_at at time zone x.tz)::date <> x.today then 'old'
      when public.member_vies_verified(p_subject, x.number) then 'valid' else 'old' end)
    from (select w.vat_regime, coalesce(nullif(w.timezone, ''), 'UTC') tz, public.workspace_today(w.id) today, m.vies_status, m.vies_vat_id,
                 m.vies_checked_at, m.vies_consultation,
                 btrim(coalesce(p_sale ->> 'vat_id', public.standalone_invoice_buyer(p_workspace_id, p_subject) ->> 'vat_id', '')) number
            from public.workspaces w join public.members m on m.id = p_subject where w.id = p_workspace_id) x;
$function$
