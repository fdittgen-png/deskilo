-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_invoice(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_s public.sessions;
  v_sv public.services;
  v_w public.workspaces;
  v_draft jsonb;
begin
  select * into v_w from public.workspaces w where w.id = p_workspace_id;
  select b.member_id into v_member from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  select s.* into v_s from public.sessions s join public.session_bookings b on b.session_id = s.id
   where s.workspace_id = p_workspace_id and b.id = p_booking_id;
  select * into v_sv from public.services sv where sv.workspace_id = p_workspace_id and sv.id = v_s.service_id;
  if v_s.currency is distinct from v_w.currency_code then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a class is invoiced in the business''s currency');
  end if;
  v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, v_member,
    (v_s.starts_at at time zone coalesce(nullif(v_w.timezone, ''), 'UTC'))::date, public.workspace_today(p_workspace_id), '', '',
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'description', v_sv.name, 'quantity', '1',
      'unit_price', trim_scale(v_s.offered_price_minor::numeric
                               / power(10::numeric, public.currency_minor_digits(v_s.currency)))::text,
      'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
      'service_id', v_sv.id, 'vat_rate_id', v_sv.vat_rate_id))));
  -- the draft is new for each attempt, so its issue has a request id of its own, made from the settlement's
  return (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid, (v_draft ->> 'revision')::int,
                                             md5('place_settle:' || p_request_id::text)::uuid) ->> 'invoice_id')::uuid;
end;
$function$
