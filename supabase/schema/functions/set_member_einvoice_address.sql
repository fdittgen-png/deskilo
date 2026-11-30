-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_einvoice_address(p_member_id uuid, p_endpoint_id text, p_endpoint_scheme text, p_subdivision text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_target public.members;
  v_id text := btrim(coalesce(p_endpoint_id, ''));
  v_scheme text := upper(btrim(coalesce(p_endpoint_scheme, '')));
  v_county text := upper(btrim(coalesce(p_subdivision, '')));
  v_refusal text;
begin
  select * into v_target from public.members where id = p_member_id;
  if v_target.id is null then
    perform public.refuse('DKL02', '{"reason": "member"}'::jsonb, 'unknown member');
  end if;
  if auth.uid() is null
     or not public.has_permission(v_target.workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'not allowed to set the e-invoicing address');
  end if;
  if length(v_id) > 120 or length(v_scheme) > 10 or length(v_county) > 10 then
    perform public.refuse('DKL02', '{"reason": "length"}'::jsonb, 'e-invoicing address too long');
  end if;
  -- #4501 -- an address names a scheme of the list (none is one no network can resolve) and an identifier of its
  -- form; the stored address is kept as it is.
  v_refusal := public.einvoice_address_refusal(v_scheme, v_id,
    v_target.einvoice_endpoint_scheme, v_target.einvoice_endpoint_id);
  if v_refusal is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', v_refusal),
      'the e-invoicing address is not of a scheme of the list');
  end if;
  update public.members
     set einvoice_endpoint_id = v_id,
         einvoice_endpoint_scheme = case when v_id = '' then '' else v_scheme end,
         billing_subdivision = v_county
   where id = p_member_id;
end;
$function$
