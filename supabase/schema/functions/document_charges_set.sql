-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charges_set(p_workspace_id uuid, p_member_id uuid, p_sent jsonb, p_lines jsonb, p_stored jsonb, p_header jsonb, p_on date, p_currency text, p_order_type text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_stored constant jsonb := case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end;
  v_on constant boolean := public.feature_effective(p_workspace_id, 'deliveryCharges') is true;
  v_currency text;
  v_own_currency text;
  v_digits integer;
  v_kept jsonb := '[]'::jsonb;   -- the lines without the automatic charges, each with its place in what was sent
  v_line jsonb;
  v_idx bigint;
  v_had jsonb;
  v_check jsonb;
  v_typed text[] := '{}';
  v_plain jsonb;
  v_numbered jsonb;
  v_allowed boolean;
  v_source text;
  v_goods boolean;
  v_shares jsonb;
  v_net bigint;
  v_taken jsonb;
  v_code public.charge_codes;
  v_group text;
  v_groups text[] := '{}';
  v_parts jsonb;
  v_total bigint;
  v_out jsonb := '[]'::jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    if not v_line ? 'charge' and (p_sent -> (v_idx::integer - 1)) ? 'charge' is not true then
      v_had := null;
      select s -> 'charge' into v_had from jsonb_array_elements(v_stored) s where s ->> 'line_id' = v_line ->> 'line_id' and s ? 'charge' limit 1;
      if v_had is not null then
        v_line := v_line || jsonb_build_object('charge', v_had);
        -- a charge stays one unit of no item, also where the app that sent it does not know it is one
        if (v_had ->> 'auto')::boolean is not true then
          v_check := public.customer_quote_line_clean(v_line, v_idx::integer) -> 'missing';
          if jsonb_array_length(v_check) > 0 then
            raise exception 'a charge is one unit of its own amount' using errcode = 'DKQ06',
              detail = (select string_agg(m, ',') from jsonb_array_elements_text(v_check) m);
          end if;
        end if;
      end if;
    end if;
    continue when (v_line #>> '{charge,auto}')::boolean;
    if v_line ? 'charge' then v_typed := v_typed || ('line_' || v_idx || '_charge'); end if;
    v_kept := v_kept || jsonb_build_array(jsonb_build_object('line', v_line, 'pos', v_idx));
  end loop;
  v_plain := (select coalesce(jsonb_agg(k -> 'line' order by i), '[]'::jsonb) from jsonb_array_elements(v_kept) with ordinality t(k, i)
               where not (k -> 'line') ? 'charge');
  if not v_on then
    if cardinality(v_typed) > 0 then
      raise exception 'delivery charges are not switched on in this business' using errcode = 'DKQ17',
        detail = array_to_string(v_typed, ':feature,') || ':feature';
    end if;
    return v_plain;
  end if;
  -- goods that come back bring no charge; a typed one is refused by the rule of the return, which knows its own lines
  if p_order_type = 'return' then
    return (select coalesce(jsonb_agg(k -> 'line' order by i), '[]'::jsonb) from jsonb_array_elements(v_kept) with ordinality t(k, i));
  end if;
  if cardinality(v_typed) = 0
     and (p_header ->> 'delivery_mode' is distinct from 'delivered'
          or not exists (select 1 from public.charge_codes c where c.workspace_id = p_workspace_id and c.active and c.auto = 'per_order')) then
    return v_plain;
  end if;

  select w.currency_code into v_own_currency from public.workspaces w where w.id = p_workspace_id;
  v_currency := coalesce(p_currency, v_own_currency);
  v_digits := public.currency_minor_digits(v_currency);
  -- numbered over everything that was sent, so a number typed twice is named by its place there
  v_numbered := public.document_lines_numbered(p_workspace_id, p_lines);
  v_goods := exists (select 1 from jsonb_array_elements(v_plain) e where e ->> 'supply' = 'goods');
  -- one share per percentage: two rates of one percentage are one rate to whoever reads the document
  with base as (
    select b.* from public.document_charge_base(p_workspace_id, p_member_id,
      (select coalesce(jsonb_agg(n), '[]'::jsonb) from jsonb_array_elements(v_numbered) n
        where exists (select 1 from jsonb_array_elements(v_plain) e where e ->> 'line_id' = n ->> 'line_id')), v_currency, p_on) b
     where not b.stopped and (b.goods or not v_goods)),
  share as (
    select (array_agg(b.vat_rate_id order by b.line_no))[1] as rate, min(b.line_no) as line_no, sum(b.net) as net
      from base b group by b.percent)
  select coalesce(jsonb_agg(jsonb_build_object('vat_rate_id', s.rate, 'line_no', s.line_no, 'net', s.net)), '[]'::jsonb),
         coalesce(sum(s.net), 0)
    into v_shares, v_net from share s;
  select e.allowed, e.source into v_allowed, v_source
    from public.sales_policy_effective(p_workspace_id, 'delivery_charges', p_member_id, p_header -> 'policies', null) e;
  -- every line a charge could go with says no for itself
  if v_allowed and v_shares = '[]'::jsonb and v_plain <> '[]'::jsonb then
    v_allowed := false;
    v_source := 'line';
  end if;
  if not v_allowed and cardinality(v_typed) > 0 then
    raise exception 'charges are stopped here' using errcode = 'DKQ17',
      detail = array_to_string(v_typed, ':' || v_source || ',') || ':' || v_source;
  end if;
  -- a document of nothing but charges: they take the rate every line without one takes
  if v_shares = '[]'::jsonb then v_shares := '[{"line_no": 0, "net": 0}]'::jsonb; end if;

  for v_line, v_idx in select k -> 'line', (k ->> 'pos')::bigint from jsonb_array_elements(v_kept) with ordinality t(k, i) order by i loop
    if not v_line ? 'charge' then
      v_out := v_out || jsonb_build_array(v_line);
      continue;
    end if;
    v_group := v_line #>> '{charge,group}';
    continue when v_group = any (v_groups);
    v_groups := v_groups || v_group;
    -- the parts of one charge are one amount, and a code switched off since stays on the draft that has it
    select jsonb_agg(k -> 'line' order by i) into v_parts from jsonb_array_elements(v_kept) with ordinality t(k, i)
     where k #>> '{line,charge,group}' = v_group;
    v_code := null;
    select * into v_code from public.charge_codes c
     where c.workspace_id = p_workspace_id and lower(c.code) = lower(v_line #>> '{charge,code}')
       and (c.active or exists (select 1 from jsonb_array_elements(v_stored) s where lower(s #>> '{charge,code}') = lower(c.code)));
    if v_code.id is null or exists (select 1 from jsonb_array_elements(v_parts) p
                                     where lower(p #>> '{charge,code}') <> lower(v_code.code) or p ->> 'basis' <> v_line ->> 'basis') then
      raise exception 'a charge names a code of the business, the same on each of its parts' using errcode = 'DKQ06',
        detail = 'line_' || v_idx || '_charge';
    end if;
    if exists (select 1 from jsonb_array_elements(v_parts) p where p ->> 'unit_price' is null) then
      -- an amount nobody typed is not split
      v_total := null;
      v_line := v_line - 'unit_price';
    else
      v_total := (select round(sum((p ->> 'unit_price')::numeric) * 10::numeric ^ v_digits) from jsonb_array_elements(v_parts) p);
    end if;
    v_out := v_out || public.document_charge_lines(
      jsonb_build_object('description', v_code.label, 'unit', '{"code": "flat", "label": "flat", "un_ece_code": "LS"}'::jsonb)
        || (v_line - 'line_id' - 'line_no' - 'origin' - 'vat_rate_id' - 'charge' - 'requested_on' - 'delivery_address' - 'policies'),
      jsonb_build_object('code', v_code.code, 'auto', false, 'group', v_group) || public.document_charge_choice(v_code), v_total,
      case when v_code.vat_mode = 'own_rate' then jsonb_build_array(jsonb_build_object('vat_rate_id', v_code.vat_rate_id, 'line_no', 0, 'net', 0))
           else v_shares end, v_digits, v_parts, '[]'::jsonb);
  end loop;

  -- an amount is configured in the business's currency: a draft in another one gets none, as it gets no configured price
  if v_allowed and v_goods and p_header ->> 'delivery_mode' = 'delivered' and v_currency = v_own_currency then
    v_taken := (select coalesce(jsonb_agg(e -> 'line_id'), '[]'::jsonb)
                       || coalesce(jsonb_agg((e ->> 'line_no')::integer) filter (where e ->> 'line_no' is not null), '[]'::jsonb)
                  from jsonb_array_elements(v_out) e);
    for v_code in select * from public.charge_codes c
                   where c.workspace_id = p_workspace_id and c.active and c.auto = 'per_order'
                     and (c.free_from_minor is null or v_net < c.free_from_minor)
                     and not exists (select 1 from jsonb_array_elements_text(coalesce(p_header -> 'charges_declined', '[]'::jsonb)) d
                                      where lower(d) = lower(c.code))
                   order by lower(c.code) loop
      select coalesce(jsonb_agg(s order by i), '[]'::jsonb) into v_parts from jsonb_array_elements(v_stored) with ordinality t(s, i)
       where (s #>> '{charge,auto}')::boolean and lower(s #>> '{charge,code}') = lower(v_code.code);
      v_out := v_out || public.document_charge_lines(
        jsonb_build_object('description', v_code.label, 'quantity', '1', 'basis', 'net', 'base_quantity', '1', 'supply', 'general',
                           'price_source', 'none', 'unit', '{"code": "flat", "label": "flat", "un_ece_code": "LS"}'::jsonb),
        jsonb_build_object('code', v_code.code, 'auto', true, 'group', coalesce(v_parts #>> '{0,charge,group}', gen_random_uuid()::text)) || public.document_charge_choice(v_code),
        v_code.amount_minor,
        case when v_code.vat_mode = 'own_rate' then jsonb_build_array(jsonb_build_object('vat_rate_id', v_code.vat_rate_id, 'line_no', 0, 'net', 0))
             else v_shares end, v_digits, v_parts, v_taken);
    end loop;
  end if;
  if jsonb_array_length(v_out) > 100 then
    raise exception 'a document has at most 100 lines, its charges included' using errcode = 'DKQ06', detail = 'lines_too_many';
  end if;
  return v_out;
end;
$function$
