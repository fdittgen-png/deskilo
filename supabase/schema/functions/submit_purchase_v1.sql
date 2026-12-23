-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.submit_purchase_v1(p_workspace_id uuid, p_purchase_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_doc public.purchase_documents;
  v_gross bigint;
  v_net bigint;
  v_tax bigint;
  v_rates int;
  v_unstated int;
  v_unknown int;
  v_assets int;
  v_lines int;
  v_percent numeric;
  v_rec bigint;
  v_unqualified int;
  v_single boolean;
  v_vat_lines boolean := false;
  v_vat jsonb := null;
  v_supply jsonb := null;
  v_desc text;
  v_event uuid;
  v_state text;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'purchases are switched off in this space';
  end if;
  v_digest := md5(auth.uid()::text || p_purchase_id::text || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'submit', v_digest);
  if v_done is not null then return v_done; end if;

  select * into v_doc from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if v_doc.id is null then raise exception 'unknown purchase'; end if;
  if v_doc.kind = 'credit_note' then
    raise exception 'a credit note is applied to its bill in a later step';
  end if;
  if v_doc.state <> 'draft' then raise exception 'only a draft can be submitted'; end if;
  if v_doc.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if v_doc.kind = 'bill' then
    -- A supplier bill goes to a second person: the submitter captured it
    -- (managePurchases, checked on the draft), the approver decides it.
    if not public.has_permission(p_workspace_id, 'managePurchases') then
      raise exception 'not allowed to capture supplier bills';
    end if;
    if v_doc.supplier_id is null then raise exception 'a bill needs its supplier'; end if;
    if v_doc.payer_kind <> 'unpaid' then
      raise exception 'only a bill still to be paid goes to approval';
    end if;
    if v_doc.original_date is null then
      perform public.refuse('DKG11', '{"field": "original_date", "reason": "missing"}'::jsonb, 'a bill needs its date');
    end if;
    perform public.purchase_check_rates(v_doc.id);
    select count(*), coalesce(sum(gross_cents), 0) into v_lines, v_gross
      from public.purchase_lines where purchase_id = v_doc.id;
    if v_lines = 0 or v_gross <= 0 then raise exception 'a bill needs an amount'; end if;
    if v_gross > 2147483647 then raise exception 'the amount of a bill is too large'; end if;
    -- Whoever sends it to approval cannot decide it either: the drafter and
    -- the sender may be two people, and neither is the second person.
    update public.purchase_documents
       set state = 'pending', submitted_by_member_id = v_me where id = v_doc.id;
    v_result := jsonb_build_object('purchase_id', v_doc.id, 'revision', v_doc.revision,
                                   'state', 'pending');
    return public.purchase_request_end(p_workspace_id, p_request_id, 'submit', v_digest, v_result);
  end if;
  if v_doc.submitter_member_id <> v_me then raise exception 'not your purchase'; end if;
  if v_doc.category = '' then raise exception 'a receipt needs a category'; end if;

  -- v_unstated: a line without a stated tax or rate (the one-rate payload
  -- needs both); v_unknown: a line whose tax is not known at all, or taxed
  -- at no stated rate.
  select count(*), coalesce(sum(gross_cents), 0),
         count(*) filter (where tax_cents is null or tax_rate_percent is null),
         count(*) filter (where tax_cents is null or (tax_cents > 0 and coalesce(tax_rate_percent, 0) <= 0)),
         count(distinct tax_rate_percent), count(*) filter (where recognition_kind = 'asset'),
         coalesce(sum(net_cents), 0), coalesce(sum(tax_cents), 0),
         coalesce(sum(recoverable_tax_cents), 0),
         count(*) filter (where tax_cents > 0 and recoverable_tax_cents is null)
    into v_lines, v_gross, v_unstated, v_unknown, v_rates, v_assets, v_net, v_tax, v_rec,
         v_unqualified
    from public.purchase_lines where purchase_id = v_doc.id;
  if v_lines = 0 or v_gross <= 0 then raise exception 'a receipt needs an amount'; end if;
  if v_gross > 2147483647 then raise exception 'the amount of a receipt is too large'; end if;
  v_single := v_unstated = 0 and v_rates = 1 and v_assets in (0, v_lines);
  if v_tax > 0 then
    if v_unknown > 0 then
      raise exception 'state the tax and the rate of every line of a taxed receipt';
    end if;
    if v_unqualified > 0 then
      raise exception 'qualify the deductible tax of every line before submitting';
    end if;
    -- Each rate's lines follow from it: line by line, or as a whole.
    if exists (
         select 1 from (
           select l.tax_rate_percent as r, sum(l.gross_cents)::bigint as g,
                  sum(l.net_cents)::bigint as n,
                  bool_and(l.net_cents = public.vat_split_net(l.gross_cents, l.tax_rate_percent)) as each_ok
             from public.purchase_lines l
            where l.purchase_id = v_doc.id and l.tax_rate_percent > 0
            group by l.tax_rate_percent) x
          where not x.each_ok and x.n <> public.vat_split_net(x.g, x.r)) then
      raise exception 'the tax amounts do not follow from the rate';
    end if;
    if public.feature_effective(p_workspace_id, 'inputVat') then
      if v_single then
        -- One rate and one class: ONE rate and ONE deductible share on the
        -- expense, as before.
        select max(tax_rate_percent) into v_percent
          from public.purchase_lines where purchase_id = v_doc.id;
        v_vat := jsonb_build_object('percent', trim_scale(v_percent),
                   'deductible_pct', trim_scale(round(v_rec::numeric * 100 / v_tax, 4)))
                 || case when v_assets > 0 then jsonb_build_object('asset', true) else '{}'::jsonb end;
      else
        v_vat_lines := true;
      end if;
    end if;
  end if;
  select l.description, l.supply into v_desc, v_supply from public.purchase_lines l
   where l.purchase_id = v_doc.id and l.line_no = 1;
  if v_lines > 1 then v_supply := null; end if;

  perform set_config('deskilo.purchase_bridge', v_doc.id::text, true);
  perform set_config('deskilo.purchase_vat_lines', case when v_vat_lines then 'on' else '' end, true);
  v_event := public.submit_expense(p_workspace_id, v_gross::int, v_doc.category,
                                   coalesce(v_desc, ''), v_supply, v_vat);
  perform set_config('deskilo.purchase_vat_lines', '', true);
  perform set_config('deskilo.purchase_bridge', '', true);

  select d.state into v_state from public.purchase_documents d where d.id = v_doc.id;
  v_result := jsonb_build_object('purchase_id', v_doc.id, 'event_id', v_event,
                                 'revision', v_doc.revision, 'state', v_state);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'submit', v_digest, v_result);
end;
$function$
