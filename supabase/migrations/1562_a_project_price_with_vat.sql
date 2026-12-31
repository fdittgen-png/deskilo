-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more key in what a request may say of a time or a sale, "sell_gross", and two in what an entry with such a price answers, "sell_gross" and
--  "sell_net". An app of the last release sends none and its prices stay prices before VAT)
-- audience: all row readers (no app role reads project_entries itself, project_work_v1 answers for it)
--
-- The price of an hour or a sale on a project may have the VAT in it.
--
--   * The entry keeps the price as it was typed and whether the VAT is in it. Every entry that stands has a price before VAT, as it had.
--   * Its line on the draft of an invoice has the same price and the same choice, so the invoice reckons it as it reckons every line.
--   * The sales and the margin of the project take what that line comes to before VAT: the same function reckons it, at the rate and for the
--     customer the invoice would, rounded once for a line and never for the price of an hour.
--   * A price given later brings the choice with it. The rate of a member on the team and the price of a milestone stay prices before VAT.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception 'the anchor does not stand exactly once: %', p_old;
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

alter table public.project_entries add column sell_gross boolean not null default false,
  add constraint project_entries_sell_gross check (not sell_gross or (sell is not null and kind in ('Time', 'Sale')));
comment on column public.project_entries.sell_gross is 'Whether the price "sell" has the VAT in it; without it the price is one before VAT.';

create function public.project_sales_net(w uuid, entries public.project_entries[])
returns table(entry uuid, net bigint)
language sql stable set search_path to 'public' as $function$
 -- what each of these entries whose price has the VAT in it comes to before VAT, in the smallest unit of the money: document_charge_base says it
 -- of a line as the issuer of invoices does. Once for each project and day, because a rate is one of a day and the customer is the project's
 with line as (
  select x.id,x.project,x.day,row_number() over (order by x.id)::int line_no,
    jsonb_build_object('quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end)::text,'unit_price',x.sell::text,
     -- a building abroad has no VAT of this seller in its price
     'basis',case when x.item is null and p.supply='property' and b.vat_regime='vat_registered'
       and public.eu_country_code(p.place_country)<>public.eu_country_code(public.member_issuer_country(w,p.customer)) and p.place_country<>'' then 'net' else 'gross' end,
     'line_id',x.id,'sells','service','supply',case when x.item is null then coalesce(p.supply,'general') else 'goods' end,'item_id',x.item,
     'vat_rate_id',coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id'),p.vat_rate_id)) said
   from unnest(entries) x join public.workspaces b on b.id=w join public.freelance_projects p on p.workspace_id=w and p.id=x.project
    left join public.services i on i.workspace_id=w and i.id=x.item
   where x.workspace_id=w and x.sell_gross
 ), day as (
  select l.project,l.day,jsonb_agg(l.said||jsonb_build_object('line_no',l.line_no)) lines from line l group by 1,2
 )
 select l.id,c.net from day d join public.freelance_projects p on p.id=d.project join public.workspaces b on b.id=w
  cross join lateral public.document_charge_base(w,p.customer,d.lines,b.currency_code,d.day) c join line l on l.line_no=c.line_no
$function$;
revoke execute on function public.project_sales_net(uuid, public.project_entries[]) from public, anon, authenticated;

do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.project_fields_check(uuid,text,jsonb)'::regprocedure),
    $a$  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null and (data->>'billable')::boolean is not false then '{"field": "sell", "reason": "missing"}'
$a$,
    $n$  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null and (data->>'billable')::boolean is not false then '{"field": "sell", "reason": "missing"}'
  when entry and (data->>'sell_gross')::boolean and (data->>'sell' is null or data->>'kind' not in ('Time','Sale')) then '{"field": "sell_gross", "reason": "unexpected"}'
$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.project_invoice_entries(uuid,text,jsonb,freelance_projects,boolean)'::regprocedure),
    $a$'basis','net','base_quantity'$a$, $n$'basis',case when e.sell_gross then 'gross' else 'net' end,'base_quantity'$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.project_book_part(uuid,text,jsonb)'::regprocedure),
    $a$   ||case when s.state is null then '{}' else jsonb_build_object('state',s.state) end$a$,
    $n$   ||case when b.sell_gross then jsonb_build_object('sell_gross',true,'sell_net',v.net) else '{}' end
   ||case when s.state is null then '{}' else jsonb_build_object('state',s.state) end$n$),
    $a$cross join lateral (select states->>b.id::text state) s;$a$,
    $n$cross join lateral (select states->>b.id::text state) s
   left join public.project_sales_net(w,page) v on v.entry=b.id;$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.project_overview(uuid,uuid)'::regprocedure),
    $a$round(q.qty*x.sell*minor)::bigint sale$a$, $n$case when x.sell_gross then v.net else round(q.qty*x.sell*minor)::bigint end sale$n$),
    $a$   left join public.project_entry_state(w,p.id) s on s.entry=x.id$a$,
    $n$   left join public.project_entry_state(w,p.id) s on s.entry=x.id
   left join public.project_sales_net(w,array(select g from public.project_entries g where g.workspace_id=w and g.project=p.id and g.sell_gross)) v on v.entry=x.id$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.project_work_v1(uuid,text,jsonb)'::regprocedure),
    $a$reservation,milestone,billable,place)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid,(booked->>'reservation')::uuid,mark.id,
$a$,
    $n$reservation,milestone,sell_gross,billable,place)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid,(booked->>'reservation')::uuid,mark.id,coalesce((data->>'sell_gross')::boolean,false),
$n$),
    $a$  if data->>'sell' is not null and (not (data->>'billable')::boolean or e.sell is not null and (not e.billable or e.sell<>(data->>'sell')::numeric)) then
   perform public.refuse('DKG11', '{"field": "sell", "reason": "unexpected"}'::jsonb, 'no price is expected here');
  end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  if e.sell is null then perform public.project_fields_check(w,'add',jsonb_build_object('kind',e.kind,'label',e.label,'day',e.day,'minutes',e.minutes,'sell',data->'sell')); end if;
  update public.project_entries set billable=not e.billable,sell=coalesce(e.sell,(data->>'sell')::numeric) where id=e.id; return '{}';
$a$,
    $n$  if (data->>'sell' is not null or e.sell is not null and (data->>'sell_gross')::boolean) and (not (data->>'billable')::boolean or e.sell is not null
    and (not e.billable or e.sell<>(data->>'sell')::numeric or e.sell_gross<>coalesce((data->>'sell_gross')::boolean,false))) then
   perform public.refuse('DKG11', '{"field": "sell", "reason": "unexpected"}'::jsonb, 'no price is expected here');
  end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  if e.sell is null then perform public.project_fields_check(w,'add',jsonb_build_object('kind',e.kind,'label',e.label,'day',e.day,'minutes',e.minutes,'sell',data->'sell','sell_gross',data->'sell_gross')); end if;
  update public.project_entries set billable=not e.billable,sell=coalesce(e.sell,(data->>'sell')::numeric),
   sell_gross=case when e.sell is null then coalesce((data->>'sell_gross')::boolean,false) else e.sell_gross end where id=e.id; return '{}';
$n$);
end
$patch$;

select public.set_deskilo_schema_version(1562);
