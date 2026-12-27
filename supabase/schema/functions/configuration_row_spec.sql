-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_spec()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select $json$[
    {"table":"workspace_units","entity":"units","name":"code","gone":"archived",
     "columns":["code","label","dimension","factor_num","factor_den","un_ece_code","sort_order"]},
    {"table":"session_rooms","entity":"class_rooms","name":"name","gone":"retired_at",
     "columns":["name","kind","capacity","reserve_own_work","reserve_from_minute","reserve_until_minute",
       "reserve_ahead_days","reserve_notice_minutes","reserve_min_minutes","reserve_max_minutes","reserve_cancel_hours",
       "reserve_approval"]},
    {"table":"service_categories","entity":"activities","name":"label","gone":"retired_at",
     "columns":["label","sort_order","variant","words","session_opens_days","session_closes_minutes",
       "session_cancel_hours","session_late_cost","session_no_show_cost","session_min_participants","session_max_places",
       "session_waiting_list","session_promote_until_minutes"]},
    {"table":"services","entity":"services","name":"name","price":"price_cents",
     "columns":["name","price_cents","active","stock","stockable","supply_class","description","duration_minutes",
       "sort_order","purchasable","sellable","min_age","offered_as","usual_capacity","level","room_kind","delivery",
       "session_opens_days","session_closes_minutes","session_cancel_hours","session_late_cost","session_no_show_cost",
       "session_min_participants","session_max_places","session_waiting_list","session_promote_until_minutes",
       "session_buffer_before_minutes","session_buffer_after_minutes","session_step_minutes","session_deposit_percent",
       "session_join","offer_unit","offer_resource","offer_party_size","offer_eligibility","offer_fees_cents"]},
    {"table":"session_entitlement_products","entity":"passes","name":"name","price":"price_minor",
     "columns":["name","kind","sessions","quota_period","quota","validity_days","price_minor","active","unit",
       "covers","validity_rule","validity_months","quota_basis","share_pct","fee_rule"]}
  ]$json$::jsonb;
$function$
