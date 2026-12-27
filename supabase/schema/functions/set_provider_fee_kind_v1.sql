-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_provider_fee_kind_v1(p_workspace_id uuid, p_provider text, p_kind text, p_effective_from date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := encode(sha256(convert_to(jsonb_build_array(p_provider, p_kind, p_effective_from)::text, 'UTF8')), 'hex');
  v_done jsonb;
  v_closed_to date;
begin
  -- the fees stand in the books of the default site; without one every site answers for them
  perform public.book_write_gate(p_workspace_id, coalesce((public.default_site(p_workspace_id)).id,
    (select s.id from public.sites s where s.workspace_id = p_workspace_id order by s.id limit 1)));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'provider_fee_kind', v_digest);
  if v_done is not null then return v_done; end if;
  if p_provider is null or p_provider not in ('paypal', 'stripe', 'mollie', 'wero') then
    raise exception 'unknown payment provider' using errcode = 'DKN02', detail = 'provider';
  end if;
  if p_kind is null or p_kind not in ('reverse_charge', 'vat_on_invoice', 'vat_free') then
    raise exception 'unknown kind of fee' using errcode = 'DKN02', detail = 'kind';
  end if;
  if p_effective_from is null then
    raise exception 'a choice holds from a day' using errcode = 'DKN02', detail = 'effective_from';
  end if;
  -- the lock of closing a period: none is closed between this look and the choice
  perform pg_advisory_xact_lock(hashtext('book-periods:' || p_workspace_id));
  select max(bp.period_to) into v_closed_to from public.book_periods bp
   where bp.workspace_id = p_workspace_id and bp.reopened_at is null;
  if p_effective_from <= v_closed_to then
    raise exception 'the books are closed up to %: the choice holds from a later day', v_closed_to
      using errcode = 'DKB08', detail = jsonb_build_object('day', v_closed_to, 'what', 'fee_kind')::text;
  end if;
  insert into public.provider_fee_kinds (workspace_id, provider, kind, effective_from)
  values (p_workspace_id, p_provider, p_kind, p_effective_from);
  return public.request_finish(p_workspace_id, p_request_id, 'provider_fee_kind', v_digest,
    jsonb_build_object('provider', p_provider, 'kind', p_kind, 'effective_from', p_effective_from));
end;
$function$
