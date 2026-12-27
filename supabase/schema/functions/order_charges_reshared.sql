-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_charges_reshared(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digits constant integer := public.currency_minor_digits(p_currency);
  v_shares jsonb;
  v_line jsonb;
  v_group text;
  v_groups text[] := '{}';
  v_parts jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(p_lines) e where e ? 'charge') then return p_lines; end if;
  with base as (
    select b.* from public.document_charge_base(p_workspace_id, p_member_id,
             (select jsonb_agg(e || jsonb_build_object('line_no', coalesce(e ->> 'line_no', i::text)) order by i)
                from jsonb_array_elements(p_lines) with ordinality t(e, i)), p_currency, p_on) b where b.goods),
  -- where every line that was delivered stops the charges for itself, the charge agreed still goes with those goods
  counted as (select * from base b where not b.stopped or not exists (select 1 from base o where not o.stopped)),
  share as (
    select (array_agg(c.vat_rate_id order by c.line_no))[1] as rate, min(c.line_no) as line_no, sum(c.net) as net
      from counted c group by c.percent)
  select jsonb_agg(jsonb_build_object('vat_rate_id', s.rate, 'line_no', s.line_no, 'net', s.net)) into v_shares from share s;
  if v_shares is null then return p_lines; end if;
  for v_line in select e from jsonb_array_elements(p_lines) with ordinality t(e, i) order by i loop
    v_group := v_line #>> '{charge,group}';
    if v_group is null then
      v_out := v_out || jsonb_build_array(v_line);
      continue;
    end if;
    continue when v_group = any (v_groups);
    v_groups := v_groups || v_group;
    select jsonb_agg(e order by i) into v_parts from jsonb_array_elements(p_lines) with ordinality t(e, i) where e #>> '{charge,group}' = v_group;
    -- the line of a code with a rate of its own says so; one saved before that was written is known by its code
    if v_line -> 'charge' ? 'with' or (jsonb_array_length(v_parts) = 1 and exists (
         select 1 from public.charge_codes c where c.workspace_id = p_workspace_id and c.vat_mode = 'own_rate'
            and lower(c.code) = lower(v_line #>> '{charge,code}'))) then
      v_out := v_out || v_parts;
      continue;
    end if;
    v_out := v_out || public.document_charge_lines(v_line - 'line_id' - 'line_no' - 'origin' - 'vat_rate_id' - 'charge' - 'unit_price',
      v_line -> 'charge', (select round(sum((p ->> 'unit_price')::numeric) * 10::numeric ^ v_digits)::bigint from jsonb_array_elements(v_parts) p),
      v_shares, v_digits, v_parts, '[]'::jsonb);
  end loop;
  -- a rate whose share was too small for a unit before can have one now: its line gets a number of its own
  if exists (select 1 from jsonb_array_elements(v_out) e where not e ? 'line_no') and exists (select 1 from jsonb_array_elements(v_out) e where e ? 'line_no') then
    v_out := public.document_lines_numbered(p_workspace_id, v_out);
  end if;
  return v_out;
end;
$function$
