-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_invoice_credit_note_v1(p_workspace_id uuid, p_invoice_id uuid, p_lines jsonb, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_note_id uuid;
  v_out jsonb;
  -- true from the moment the figures are read: what ends the sub-block then is its own error
  v_read boolean := false;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  begin
    v_note_id := (public.invoice_credit_note_lines_core(p_workspace_id, p_invoice_id, gen_random_uuid(), p_lines, v_actor,
                                                        null, p_goods) ->> 'invoice_id')::uuid;
    with origins as (
      -- where the goods of the credited lines were sold from
      select distinct l.id, l.name, l.code
        from public.invoices c
        cross join lateral jsonb_array_elements(c.lines) cl
        join public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
          on sm.invoice_line_id::text = cl #>> '{commercial,credits_line_id}'
        join public.stock_movements x on x.workspace_id = p_workspace_id and x.id = sm.movement_id
        join public.stock_locations l on l.id = x.from_location_id
       where c.id = v_note_id and cl ->> 'supply' = 'goods'
    )
    select jsonb_build_object(
             'net_cents', -t.net, 'vat_cents', -t.vat, 'total_cents', -c.total_cents, 'currency', c.currency,
             'still_due_cents', public.invoice_still_due_cents(p_invoice_id),
             'refund_due_cents', public.credit_note_refund_due_cents(v_note_id),
             'has_goods', exists (select 1 from origins),
             'goods_places', coalesce((select jsonb_agg(jsonb_build_object('id', o.id,
                               'name', coalesce(nullif(o.name, ''), o.code)) order by o.name, o.code) from origins o), '[]'::jsonb))
      into strict v_out
      from public.invoices c
      cross join lateral (select coalesce(sum((e ->> 'net_cents')::bigint), 0) as net, coalesce(sum((e ->> 'vat_cents')::bigint), 0) as vat
                            from jsonb_array_elements(c.vat_totals) e) t
     where c.id = v_note_id;
    v_read := true;
    raise exception 'preview' using errcode = 'DKGZZ';
  exception when sqlstate 'DKGZZ' then
    if not v_read then raise; end if;
  end;
  return v_out;
end
$function$
