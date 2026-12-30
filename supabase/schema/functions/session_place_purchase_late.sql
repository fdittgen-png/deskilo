-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_purchase_late(p_purchase uuid, p_kind text, p_ref uuid, p_amount bigint, p_ledger uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sources jsonb;
begin
  select coalesce(jsonb_agg(e) filter (where not (e ->> 'kind' = p_kind and e ->> 'ref' = p_ref::text)), '[]'::jsonb)
    into v_sources
    from public.session_place_purchases d, jsonb_array_elements(d.late_sources) e
   where d.id = p_purchase;
  if p_amount > 0 then
    v_sources := v_sources || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', p_kind, 'ref', p_ref,
                   'amount_minor', p_amount, 'ledger_entry_id', p_ledger, 'at', public.business_now((select d.workspace_id from public.session_place_purchases d where d.id = p_purchase)))));
  end if;
  update public.session_place_purchases d
     set late_sources = coalesce(v_sources, '[]'::jsonb),
         late_minor = (select coalesce(sum((e ->> 'amount_minor')::bigint), 0)
                         from jsonb_array_elements(coalesce(v_sources, '[]'::jsonb)) e),
         reconcile_state = case when coalesce(jsonb_array_length(v_sources), 0) = 0 then null
                                when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then 'open'
                                else d.reconcile_state end,
         reconciled_by = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconciled_by end,
         reconciled_at = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconciled_at end,
         reconcile_note = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconcile_note end
   where d.id = p_purchase;
end;
$function$
