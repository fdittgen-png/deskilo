-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_line_addresses_set(p_workspace_id uuid, p_subject uuid, p_sent jsonb, p_lines jsonb, p_stored jsonb, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_pick jsonb;
  v_held jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_sent := p_sent -> (v_idx::integer - 1);
    v_pick := v_line -> 'delivery_address';
    v_held := null;
    if p_header ->> 'delivery_mode' = 'delivered' and v_line ->> 'supply' = 'goods' then
      select s -> 'delivery_address' into v_held
        from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
       where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
       limit 1;
      if not v_sent ? 'delivery_address' then
        v_pick := null;
      elsif v_pick is null then
        v_held := null;
      elsif v_held is not null and v_sent -> 'delivery_address' ? 'street' then
        -- a copy sent back as it was read chooses nothing
        v_pick := null;
      end if;
      -- a stored address without a street is a choice to take again
      if v_pick is null and v_held is not null and not v_held ? 'street' then v_pick := v_held; end if;
      if v_pick is not null then
        begin
          v_held := public.document_addresses_set(p_workspace_id, p_subject,
            jsonb_build_object('delivery_mode', 'delivered', 'addresses', jsonb_build_object('delivery', v_pick)))
            #> '{addresses,delivery}';
        exception when sqlstate 'DKQ06' then
          v_held := null;
        end;
        if v_held is null then
          raise exception 'the goods of a line go to an address of the customer' using errcode = 'DKQ06',
            detail = 'line_' || v_idx || '_delivery_address';
        end if;
      end if;
    end if;
    v_out := v_out || jsonb_build_array((v_line - 'delivery_address')
      || case when v_held is null then '{}'::jsonb else jsonb_build_object('delivery_address', v_held) end);
  end loop;
  return v_out;
end;
$function$
