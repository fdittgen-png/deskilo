-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_shares(p_workspace_id uuid, p_day date, p_parts jsonb, p_deposits jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_regime text;
  v_parts jsonb[];
  v_left numeric[];
  v_worth bigint[];
  v_share bigint[];
  v_open int[];
  v_full int[];
  v_same boolean;
  v_rest bigint;
  v_all numeric;
  v_part record;
  v_d record;
  v_out jsonb := '[]'::jsonb;
  i int;
begin
  select coalesce(w.vat_regime, 'not_subject') into v_regime from public.workspaces w where w.id = p_workspace_id;
  select array_agg(p order by no), array_agg(1::numeric order by no) into v_parts, v_left from jsonb_array_elements(p_parts) with ordinality b (p, no);
  for v_d in
    select x.*, f.fits, f.changed
      from (select e.o, (e.d ->> 'percent')::numeric as percent, e.d ->> 'category' as category, e.d ->> 'for' as kind,
                   (e.d ->> 'day')::date as day, (e.d ->> 'gross_minor')::bigint as gross
              from jsonb_array_elements(p_deposits) with ordinality e (d, o)) x
     cross join lateral (
       select coalesce(array_agg(y.no order by y.no) filter (where y.had), array_agg(y.no order by y.no) filter (where y.said)) as fits,
              coalesce(bool_or(y.percent <> x.percent) filter (where y.had), false) as changed
         from (select b.no::int as no, (b.p ->> 'percent')::numeric as percent,
                      case when (b.p ->> 'fixed')::boolean then (b.p ->> 'percent')::numeric = x.percent
                           else public.vat_rate_had((b.p ->> 'rate')::uuid, x.day, x.percent) end as had,
                      -- a percentage that was agreed, for a rate entered late: no better match is known
                      coalesce((b.p ->> 'agreed')::boolean, false) and (b.p ->> 'percent')::numeric = x.percent as said
                 from unnest(v_parts) with ordinality b (p, no)
                -- a line without VAT because of who buys or where is no matter of a rate
                where b.p ->> 'category' = case when (b.p ->> 'percent')::numeric > 0 then 'S' else public.vat_zero_category(p_workspace_id, v_regime, p_day) end
                  and x.category = case when x.percent > 0 then 'S' else public.vat_zero_category(p_workspace_id, v_regime, x.day) end) y) f
     where x.gross > 0 and f.fits is not null
     order by cardinality(f.fits), x.day desc, x.o
  loop
    -- a price without VAT is worth at the old rate what the order said: each line with its own rounding
    select array_agg(case when p ->> 'basis' = 'gross' then (p ->> 'gross')::bigint
                          else (select sum(n::bigint + round(n::bigint * v_d.percent / 100))::bigint from jsonb_array_elements_text(p -> 'nets') n) end order by no)
      into v_worth from unnest(v_parts) with ordinality b (p, no);
    v_share := array_fill(0::bigint, array[cardinality(v_parts)]);
    v_rest := v_d.gross;
    -- first the lines of the kind the deposit was for; the others only for what those no longer hold after an amendment
    foreach v_same in array array[true, false] loop
      select coalesce(array_agg(f), '{}') into v_open from unnest(v_d.fits) f
       where ((v_parts[f] ->> 'kind') = v_d.kind) = v_same and round(v_left[f] * v_worth[f]) > 0;
      while v_rest > 0 and cardinality(v_open) > 0 loop
        select sum(v_worth[f]) into v_all from unnest(v_open) f;
        -- a line that would give more than it has gives what it has, and the rest is shared again
        select coalesce(array_agg(f), '{}') into v_full from unnest(v_open) f where v_rest * v_worth[f] / v_all > round(v_left[f] * v_worth[f]);
        if cardinality(v_full) > 0 then
          foreach i in array v_full loop
            v_share[i] := round(v_left[i] * v_worth[i])::bigint;
            v_rest := v_rest - v_share[i];
            v_open := array_remove(v_open, i);
          end loop;
          continue;
        end if;
        for v_part in
          select s.f, s.units + case when s.rank <= v_rest - sum(s.units) over () then 1 else 0 end as cents
            from (select f, div(v_rest * v_worth[f], v_all) as units, row_number() over (order by mod(v_rest * v_worth[f], v_all) desc, f) as rank
                    from unnest(v_open) f) s loop
          v_share[v_part.f] := v_part.cents::bigint;
        end loop;
        v_rest := 0;
      end loop;
    end loop;
    for i in 1 .. cardinality(v_parts) loop
      if v_share[i] <> 0 then v_left[i] := v_left[i] - v_share[i]::numeric / v_worth[i]; end if;
    end loop;
    v_out := v_out || jsonb_build_array(jsonb_build_object('o', v_d.o, 'changed', v_d.changed, 'fits', to_jsonb(v_d.fits),
               'shares', to_jsonb(v_share), 'worth', to_jsonb(v_worth), 'left', to_jsonb(v_left), 'rest', v_rest));
  end loop;
  return v_out;
end
$function$
