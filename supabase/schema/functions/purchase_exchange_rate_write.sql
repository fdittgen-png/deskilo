-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_exchange_rate_write(p_workspace_id uuid, p_purchase_id uuid, p_member_id uuid, p_rate jsonb)
 RETURNS document_exchange_rates
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_doc public.purchase_documents;
  v_space text;
  v_rate numeric;
  v_day date;
  v_source text := nullif(p_rate ->> 'source', '');
  v_row public.document_exchange_rates;
  v_recorder uuid;
begin
  select * into v_doc from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id
   for update;
  if v_doc.id is null then raise exception 'unknown purchase'; end if;
  select w.currency_code into v_space from public.workspaces w where w.id = p_workspace_id;
  if v_doc.currency = v_space then
    raise exception 'the purchase is in the currency of the space' using errcode = '22023';
  end if;
  begin
    v_rate := (p_rate ->> 'rate')::numeric;
    v_day := (p_rate ->> 'rate_date')::date;
  exception when others then
    raise exception 'a rate is a positive number with its date' using errcode = '22023';
  end;
  if v_rate is null or v_rate <= 0 or v_rate >= 100000000 or scale(v_rate) > 10 or v_day is null then
    raise exception 'a rate is a positive number with its date' using errcode = '22023';
  end if;
  if not exists (select 1 from public.exchange_rate_sources s where s.code = v_source and s.active) then
    raise exception 'unknown rate source' using errcode = '22023';
  end if;
  select * into v_row from public.document_exchange_rates x
   where x.workspace_id = p_workspace_id and x.document_kind = 'purchase' and x.document_id = v_doc.id
   for update;
  if v_row.id is not null and v_doc.state not in ('draft', 'pending') then
    raise exception 'the rate of an approved purchase is fixed' using errcode = '22023';
  end if;
  if v_row.id is null and v_doc.state not in ('draft', 'pending', 'approved') then
    raise exception 'only an open or approved purchase receives a rate' using errcode = '22023';
  end if;
  if (v_row.currency, v_row.functional_currency, v_row.rate, v_row.rate_date, v_row.source)
     = (v_doc.currency, v_space, v_rate, v_day, v_source) then
    return v_row;
  end if;
  select x.recorded_by_member_id into v_recorder from public.document_exchange_rates x
   where x.workspace_id = p_workspace_id and x.document_kind = 'purchase' and x.document_id = v_doc.original_document_id
     and (x.currency, x.functional_currency, x.rate, x.rate_date, x.source) = (v_doc.currency, v_space, v_rate, v_day, v_source);
  if not found then v_recorder := p_member_id; end if;
  insert into public.document_exchange_rates
    (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date,
     source, recorded_by_member_id)
  values (p_workspace_id, 'purchase', v_doc.id, v_doc.currency, v_space, v_rate, v_day, v_source, v_recorder)
  on conflict (workspace_id, document_kind, document_id) do update
    set currency = excluded.currency, functional_currency = excluded.functional_currency,
        rate = excluded.rate, rate_date = excluded.rate_date, source = excluded.source,
        recorded_by_member_id = excluded.recorded_by_member_id,
        revision = public.document_exchange_rates.revision + 1
  returning * into v_row;
  return v_row;
end;
$function$
