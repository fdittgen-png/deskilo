-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three columns that may be empty, three new keys in answers and on lines; an app of the last release saves and invoices its projects as before,
--  and what it does not send about the building stays as it was)
--
-- Work on a building is taxed where the building stands, not where the business is.
--   * A project about work on a building keeps the country of the building and whether the business has said that the customer owes the VAT
--     there. Its invoice lines carry both when that is another country than the seller's.
--   * An invoice never puts the seller's own VAT on such a line by itself: it asks for that word first (line_<n>_place_vat). With it, a
--     business is invoiced without VAT, AE inside the Union, else G. For anybody else the seller would have to register there, which is
--     refused by name (line_<n>_place_vat_buyer).
--   * The VAT return keeps such work apart from what its boxes read.
--   * Reverse charge, export or exempt, set on the customer by hand, decides as before; domestic speaks of the sales at home alone, a seller without VAT is asked nothing, and a line at home, or one that
--     names no country, is judged as before.

-- An event of a project may say where it takes place.
-- audience: all row readers
alter table public.project_entries add column place text check (place is null or kind = 'Event' and char_length(place) between 1 and 120);
comment on column public.project_entries.place is 'Where an event takes place, as it was typed; empty where nobody said it, and on every other kind of entry.';

-- audience: all row readers
alter table public.freelance_projects add column place_country text
  check (place_country is null or public.country_code_ok(place_country, false)), add column place_vat_reviewed boolean;
comment on column public.freelance_projects.place_country is 'The country the building stands in, for work on a building; empty means the country of the business.';
comment on column public.freelance_projects.place_vat_reviewed is 'The business has said that the customer owes the VAT in the country of the building; empty means it has not.';

-- A member sees where the events given to them take place, and nothing more of the project than before.
-- restates 1420: 1 of 141 lines change
CREATE OR REPLACE FUNCTION public.project_member_time(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  me public.members; p public.freelance_projects;
  was public.project_entries; e public.project_entries;
  key_id uuid := (data->>'id')::uuid;
  asked uuid := md5('add:'||key_id)::uuid; -- the request an issuer's add would be
  booked jsonb;
  zone_name text := (select coalesce(nullif(timezone,''),'UTC') from public.workspaces where id=w);
begin
  select * into me from public.members m where m.workspace_id=w and m.user_id=auth.uid() and m.status='active';
  if me.id is null or me.is_kiosk or not public.has_permission(w,'recordProjectTime') or (op<>'mine' and public.mcp_is_delegated()) then
    perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to record time');
  end if;
  if not public.feature_effective(w,'standaloneInvoicing') or not public.feature_effective(w,'projectTime') then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'members'' time is off');
  end if;
  if op='mine' then
    return (with team as materialized (
        select x.* from public.freelance_projects x where x.workspace_id=w
          and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id))
      select jsonb_build_object(
        'projects',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'starts',t.starts,'ends',t.ends,'closed_on',t.closed_on)
          order by t.starts desc,t.id),'[]') from team t),
        'entries',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'state',coalesce(x.review,'posted'),
            'reason',case when x.review='returned' then (select d.reason from public.event_decisions d where d.event_id=x.event and d.reason is not null limit 1) end)
          order by x.day desc,x.at_time,x.id),'[]')
          from public.project_entries x where x.workspace_id=w and x.kind='Time' and x.worker=me.id),
        'events',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'place',x.place,'done_on',x.done_on)||case when x.reservation is null then '{}' else jsonb_build_object('removable',x.created_by_user=me.user_id)||public.project_entry_booking(w,x.reservation,x.at_time,x.minutes) end order by x.day,x.at_time nulls first,x.id),'[]')
          from public.project_entries x where x.workspace_id=w and x.kind='Event' and x.worker=me.id and x.project in (select t.id from team t))));
  end if;
  if key_id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required'); end if;
  select * into was from public.project_entries x
   where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Time' and x.worker=me.id;
  if op='remove' and was.id is null then
    -- an event they reserved a place for is theirs to take out again; the booking stays
    delete from public.project_entries x where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Event'
      and x.worker=me.id and x.reservation is not null and x.created_by_user=me.user_id;
    if found then return '{}'; end if;
  end if;
  -- what is theirs stays theirs to take back or out after they left the team; everything else asks for the team, and a project that is
  -- not theirs answers as one that does not exist
  if was.id is null or op in ('add','submit') then
    select * into p from public.freelance_projects x where x.workspace_id=w and x.id=(data->>'project')::uuid
      and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id) for update;
    if p.id is null then perform public.refuse('DKN01', '{"reason": "team"}'::jsonb, 'not on the team of this project'); end if;
  end if;
  if op='withdraw' and was.review='awaiting' then
    -- without a lock on the entry: a decision takes the request first and the entry after it, and so does this
    if exists(select from public.events x where x.id=was.event and x.status='pending') then
      perform public.withdraw_event_v1(w,md5('withdraw:'||was.event)::uuid,was.event);
    else -- the request is gone, and with it everybody who could decide it
      update public.project_entries set review='returned' where id=was.id and event is not distinct from was.event and review='awaiting';
    end if;
    return '{}';
  end if;
  if op='add' and data->>'kind'='Event' and data->>'reservation' is not null then
    -- a place they reserved for themselves becomes an event of the project; a member plans nothing else there
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    booked:=public.project_booking_times(w,data);
    if (booked->>'member')::uuid is distinct from me.id then perform public.refuse('DKN01', '{"reason": "booking"}'::jsonb, 'not your booking'); end if;
    if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
    if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
    perform public.project_fields_check(w,'add',jsonb_build_object('kind','Event','label',data->>'label','worker',me.id)||(booked-'member'));
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,reservation)
      values(key_id,w,p.id,'Event',data->>'label',me.id,(booked->>'day')::date,(booked->>'at_time')::timestamptz,(booked->>'minutes')::int,(booked->>'reservation')::uuid)
      on conflict do nothing returning * into e;
    if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
    if e.day<p.starts or e.day>p.ends or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
      perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
    end if;
    return public.command_request_end(w,asked,'{}');
  end if;
  if op='add' then
    if data->>'kind' is distinct from 'Time' then perform public.refuse('DKG11', '{"field": "kind", "reason": "unexpected"}'::jsonb, 'a member records time'); end if;
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    e.id:=key_id; e.workspace_id:=w; e.project:=p.id; e.kind:='Time'; e.worker:=me.id;
    e.sell:=(select t.sell from public.project_entries t where t.workspace_id=w and t.project=p.id and t.kind='Partner' and t.worker=me.id
      order by t.sell is null,t.created_datetime desc,t.id limit 1);
    -- the member is told that something is missing on the team, never what
    if e.sell is null then perform public.refuse('DKG11', '{"field": "team", "reason": "no_rate"}'::jsonb, 'the team row has no rate yet'); end if;
  else
    if was.id is null and op='remove' and not exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.id=key_id) then
      return '{"replayed": true}'; -- it is out already
    end if;
    select * into e from public.project_entries x where x.id=was.id for update;
    if e.id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'no time of yours'); end if;
    was:=e;
  end if;
  if op in ('add','submit') then
    if data ? 'label' then e.label:=data->>'label'; end if;
    if data ? 'day' then e.day:=(data->>'day')::date; end if;
    if data ? 'at_time' then e.at_time:=(data->>'at_time')::timestamptz; end if;
    if data ? 'minutes' then e.minutes:=(data->>'minutes')::int; end if;
    -- the first answer was lost: what is sent stands already
    if op='submit' and e.review is distinct from 'returned' and e is not distinct from was then return '{"replayed": true}'; end if;
  end if;
  if op in ('submit','remove','withdraw') and e.review is null then
    perform public.refuse('DKG11', '{"field": "id", "reason": "posted"}'::jsonb, 'the time was accepted');
  elsif op in ('submit','remove') and e.review='awaiting' then
    perform public.refuse('DKG11', '{"field": "id", "reason": "not_ready", "state": "awaiting"}'::jsonb, 'the time awaits a decision: take it back first');
  elsif op='withdraw' then
    return '{"replayed": true}'; -- it is back already
  elsif op='remove' then
    delete from public.project_entries where id=e.id;
    return '{}';
  end if;
  if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Time','label',e.label,'day',e.day,'minutes',e.minutes,'sell',e.sell,'worker',me.id));
  if e.minutes>1440 then perform public.refuse('DKG11', '{"field": "minutes", "reason": "too_large"}'::jsonb, 'a day has 24 hours'); end if;
  if e.day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  e.review:=null;
  e.event:=null;
  if (public.setting_value(w,'project.member_time_review')#>>'{}')::boolean then
    e.review:='awaiting';
    e.event:=gen_random_uuid();
  end if;
  if op='add' then
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,sell,review,event)
      values(e.id,w,p.id,'Time',e.label,me.id,e.day,e.at_time,e.minutes,e.sell,e.review,e.event) on conflict do nothing;
    if not found then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  else
    update public.project_entries set label=e.label,day=e.day,at_time=e.at_time,minutes=e.minutes,review=e.review,event=e.event where id=e.id;
  end if;
  if e.event is not null then
    -- 'submitted' expires after seven days; what is 'created' would be accepted by then
    insert into public.events(id,workspace_id,type,action,actor_member_id,subject_member_id,payload,status)
      values(e.event,w,'project_time','submitted',me.id,me.id,jsonb_build_object('project_id',p.id,'project',p.title,'entry_id',e.id,
        'day',e.day,'minutes',e.minutes,'description',e.label),'pending');
  end if;
  return case when op='add' then public.command_request_end(w,asked,'{}') else '{}' end;
end $function$;
revoke execute on function public.project_member_time(uuid, text, jsonb) from public, anon, authenticated;

-- What work on a building that stands in another country than the seller's comes to, one rule with buildingVat in the app. '' leaves the
-- line to supply_vat_category_for; a category in capitals is the line's; a small word is what the invoice still has to be told.
create function public.building_vat_category(p_treatment text, p_seller_regime text, p_seller_country text, p_place_country text,
  p_place_known boolean, p_place_reviewed boolean, p_buyer_capacity text)
 returns text language sql stable set search_path to 'public'
as $function$
  select case
    -- 'domestic' speaks of the sales at home: it is no word about the VAT of another country
    when p_treatment in ('export', 'exempt', 'reverse_charge') then ''
    when coalesce(p_seller_regime, '') <> 'vat_registered' then ''
    when public.eu_country_code(p_place_country) in ('', public.eu_country_code(p_seller_country)) then ''
    when p_place_known is not true then 'place_country'
    when p_place_reviewed is not true then 'place_vat'
    when coalesce(p_buyer_capacity, '') <> 'business' then 'place_vat_buyer'
    when public.is_eu_country(p_seller_country) and public.is_eu_country(p_place_country) then 'AE'
    else 'G'
  end;
$function$;
revoke execute on function public.building_vat_category(text, text, text, text, boolean, boolean, text) from public, anon, authenticated;

-- What was sent for a project is checked: the country of the building is one, and only work on a building has one. Of its entries only an
-- event has a place.
-- restates 1398
CREATE OR REPLACE FUNCTION public.project_fields_check(w uuid, op text, data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 entry boolean := op in ('add','convert');
 name text := case when entry then 'label' else 'title' end;
 first_day text := case when entry then 'day' else 'starts' end;
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 kept public.freelance_projects; -- the project as it stands: what it has may stay, also after it left the lists
 field text;
 amount numeric;
 wrong jsonb;
 goods jsonb; -- what the issuer of invoices finds missing on a line of this item
begin
 if not entry then select * into kept from public.freelance_projects where workspace_id=w and id=(data->>'id')::uuid; end if;
 wrong:=case
  when coalesce(trim(data->>name),'')='' then jsonb_build_object('field',name,'reason','missing')
  when length(trim(data->>name))>(case when entry then 180 else 90 end) then jsonb_build_object('field',name,'reason','too_long')
  when entry and (data->>'kind' in ('Time','Sale','Purchase','Event','Partner')) is not true then '{"field": "kind", "reason": "unknown"}'
  when data->>first_day is null then jsonb_build_object('field',first_day,'reason','missing')
  when entry and data->>'minutes' is null then '{"field": "minutes", "reason": "missing"}'
  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null then '{"field": "sell", "reason": "missing"}'
  when entry and data->>'supplier' is null and (data->>'kind'='Purchase' or data->>'kind'='Partner' and data->>'worker' is null) then '{"field": "supplier", "reason": "missing"}'
  when entry and data->>'kind'='Time' and data->>'supplier' is null and data ? 'worker' and data->>'worker' is null then '{"field": "worker", "reason": "missing"}'
  when entry and data->>'kind' in ('Sale','Purchase') and data->>'worker' is not null then '{"field": "worker", "reason": "unexpected"}'
  when entry and data->>'worker' is not null and data->>'supplier' is not null then '{"field": "worker", "reason": "not_both"}'
  when entry and data->>'kind'<>'Sale' and coalesce(data->>'quantity',data->>'unit',data->>'item',data->>'variant') is not null then
   jsonb_build_object('field',(select f from unnest(array['quantity','unit','item','variant']) f where data->>f is not null limit 1),'reason','unexpected')
  when entry and data->>'kind'<>'Event' and nullif(btrim(data->>'place'),'') is not null then '{"field": "place", "reason": "unexpected"}'
  when entry and length(btrim(data->>'place'))>120 then '{"field": "place", "reason": "too_long"}'
  when entry and length(trim(data->>'unit'))>20 then '{"field": "unit", "reason": "too_long"}'
  when entry and data->>'item' is null and data->>'variant' is not null then '{"field": "item", "reason": "missing"}'
  -- a category picked from the list replaces the text beside it, so only a typed one is measured
  when not entry and nullif(data->>'category_id','') is null and length(trim(data->>'category'))>60 then '{"field": "category", "reason": "too_long"}'
  when not entry and (data->>'ends')::date<(data->>'starts')::date then '{"field": "ends", "reason": "before_start"}'
  when not entry and data->>'lead' is not null and (data->>'lead')::uuid is distinct from kept.lead and not exists(select from public.members m
    where m.workspace_id=w and m.id=(data->>'lead')::uuid and m.status='active' and not m.is_kiosk) then '{"field": "lead", "reason": "unknown"}'
  when not entry and data->>'supply' not in ('general','property') then '{"field": "supply", "reason": "unknown"}'
  when not entry and nullif(btrim(data->>'place_country'),'') is not null and (case when data ? 'supply' then data->>'supply' else kept.supply end) is distinct from 'property' then
   '{"field": "place_country", "reason": "unexpected"}'
  when not entry and nullif(btrim(data->>'place_country'),'') is not null and public.country_known(public.eu_country_code(data->>'place_country'),'postal') is not true then
   '{"field": "place_country", "reason": "unknown"}'
  when not entry and data->>'vat_rate_id' is not null and (data->>'vat_rate_id')::uuid is distinct from kept.vat_rate_id and not exists(select
    from public.vat_rates r where r.workspace_id=w and r.id=(data->>'vat_rate_id')::uuid and r.active) then '{"field": "vat_rate_id", "reason": "unknown"}' end;
 if wrong is null and entry and data->>'item' is not null then
  -- the issuer of invoices is asked, so that no sale is filed whose invoice it would refuse; the two countries are the invoice's to judge
  goods:=public.standalone_invoice_goods_input(w,jsonb_build_object('item_id',data->'item','variant_id',data->'variant','unit',jsonb_build_object('code',trim(data->>'unit'))),1,'','','auto')->'missing';
  wrong:=case when goods ? 'line_1_goods_off' then '{"field": "item", "reason": "goods_off"}'
   when goods ? 'line_1_item' then '{"field": "item", "reason": "unknown"}'
   when goods ? 'line_1_variant' then jsonb_build_object('field','variant','reason',case when data->>'variant' is null then 'missing' else 'unknown' end)
   when goods ? 'line_1_unit' then '{"field": "unit", "reason": "unknown"}' end;
 end if;
 foreach field in array case when entry then array['sell','cost','cost_net','minutes','quantity'] else array['hours','budget','cost_budget'] end loop
  exit when wrong is not null;
  amount:=(data->>field)::numeric;
  if field='hours' then amount:=round(amount,2); end if; -- as the column keeps them
  if field='quantity' then digits:=6; end if; -- as a line of an invoice keeps it; it comes last
  if amount<=0 or amount='NaN' then wrong:=jsonb_build_object('field',field,'reason','not_positive');
  elsif amount>(case field when 'minutes' then 525600 when 'hours' then 99999999 when 'quantity' then 999999999999 when 'budget' then 999999999999 when 'cost_budget' then 999999999999 else 9999999999 end) then
   wrong:=jsonb_build_object('field',field,'reason','too_large');
  elsif field not in ('hours','minutes') and scale(trim_scale(amount))>digits then
   wrong:=jsonb_build_object('field',field,'reason','precision','digits',digits);
  end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $function$;

-- The projects a book reads say where the building stands and whether its VAT was judged.
-- restates 1420: 2 of 97 lines change
CREATE OR REPLACE FUNCTION public.project_book_part(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 most constant int := 1000;
 longest constant interval := make_interval(days => 400);
 buys boolean := public.has_permission(w,'managePurchases');
 only_project uuid := case when op='entries' then (data->>'project')::uuid end;
 since timestamptz := (data->>'from')::timestamptz;
 until timestamptz := (data->>'to')::timestamptz;
 after jsonb := nullif(data->'after','null');
 zone_name text := (select coalesce(nullif(x.timezone,''),'UTC') from public.workspaces x where x.id=w);
 whole_days boolean := coalesce((data->>'whole_days')::boolean,false);
 marks boolean := public.feature_effective(w,'projectMilestones');
 first_date date; final_date date;
 last_day date; last_hour timestamptz; last_id uuid;
 page public.project_entries[];
 in_all int;
 states jsonb := '{}';
 next jsonb;
 answer jsonb;
begin
 if op='projects' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'category',a.category,'category_id',a.category_id,
     'customer',a.customer,'starts',a.starts,'ends',a.ends,'hours',a.hours,'budget',a.budget,'lead',a.lead,'supply',a.supply,'vat_rate_id',a.vat_rate_id,
     'place_country',a.place_country,'place_vat_reviewed',a.place_vat_reviewed,
     'revision',a.revision,'closed_on',a.closed_on)||case when buys then jsonb_build_object('cost_budget',a.cost_budget) else '{}' end order by a.starts desc,a.id),'[]')
    from public.freelance_projects a where a.workspace_id=w));
 end if;
 if after is not null then
  -- the place where the part before it ended: a place in the order and no right to read anything
  if jsonb_typeof(after)<>'object' or after->>'id' is null or (op='entries' and after->>'day' is null) or (op='dated' and after->>'at_time' is null) then
   perform public.refuse('DKG11', '{"field": "after", "reason": "invalid"}'::jsonb, 'the place to read on from is not one');
  end if;
  last_day:=(after->>'day')::date; last_hour:=coalesce((after->>'at_time')::timestamptz,'infinity'); last_id:=(after->>'id')::uuid;
 end if;
 if op='entries' then
  if not exists(select from public.freelance_projects a where a.workspace_id=w and a.id=only_project) then
   perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project');
  end if;
  select count(*) into in_all from public.project_entries b where b.workspace_id=w and b.project=only_project and (b.supplier is null or buys);
  -- an entry without an hour stands after those of its day that have one
  page:=array(select b from public.project_entries b where b.workspace_id=w and b.project=only_project and (b.supplier is null or buys)
    and (after is null or b.day<last_day or (b.day=last_day and (coalesce(b.at_time,'infinity'),b.id)>(last_hour,last_id)))
   order by b.day desc,coalesce(b.at_time,'infinity'),b.id limit most+1);
 else
  if since is null then perform public.refuse('DKG11', '{"field": "from", "reason": "missing"}'::jsonb, 'a begin is required'); end if;
  if until is null then perform public.refuse('DKG11', '{"field": "to", "reason": "missing"}'::jsonb, 'an end is required'); end if;
  if until<=since then perform public.refuse('DKG11', '{"field": "to", "reason": "before_start"}'::jsonb, 'the end lies before the begin'); end if;
  if until>since+longest then perform public.refuse('DKG11', '{"field": "to", "reason": "too_long"}'::jsonb, 'at most 400 days are read at once'); end if;
  -- the days of the business the two moments touch; one that ends at midnight does not touch the day that begins there
  first_date:=(since at time zone zone_name)::date;
  final_date:=((until-make_interval(secs => 0.000001)) at time zone zone_name)::date;
  select (select count(*) from public.project_entries b where b.workspace_id=w and b.at_time>=since and b.at_time<until and (b.supplier is null or buys))
   +(select count(*) from public.project_entries b where b.workspace_id=w and whole_days and b.kind='Event' and b.at_time is null
      and b.day between first_date and final_date and (b.supplier is null or buys)) into in_all;
  -- an event without an hour has its place at the begin of its day
  page:=array(select d.b from (
     select b,b.at_time as hour from public.project_entries b where b.workspace_id=w and b.at_time>=greatest(since,last_hour) and b.at_time<until
      and (b.supplier is null or buys)
     union all
     select b,b.day::timestamp at time zone zone_name from public.project_entries b where b.workspace_id=w and whole_days and b.kind='Event' and b.at_time is null
      and b.day between first_date and final_date and (b.supplier is null or buys)) d
    where after is null or (d.hour,(d.b).id)>(last_hour,last_id)
   order by d.hour,(d.b).id limit most+1);
 end if;
 if cardinality(page)>most then
  next:=jsonb_build_object('at_time',case when op='dated' then coalesce(page[most].at_time,page[most].day::timestamp at time zone zone_name) else page[most].at_time end,'id',page[most].id)||case when op='entries' then jsonb_build_object('day',page[most].day) else '{}' end;
  page:=page[1:most];
 end if;
 -- looked up by its key, not joined: a planner without figures would go through all states for each entry
 if exists(select from unnest(page) b where b.kind in ('Time','Sale')) then
  select coalesce(jsonb_object_agg(s.entry,s.state),'{}') into states from public.project_entry_state(w,only_project) s;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'project',b.project,'kind',b.kind,'label',b.label,'day',b.day,'minutes',b.minutes,'at_time',b.at_time,
    'sell',b.sell,'created_by_user',b.created_by_user,'worker',b.worker,'done_on',b.done_on,'quantity',b.quantity,'unit',b.unit,'item',b.item,'variant',b.variant,
    -- an entry whose line was taken out of its draft names no draft
    'invoice',case when s.state is null or s.state not in ('ready','not_billable') then b.invoice end)
   ||case when s.state is null then '{}' else jsonb_build_object('state',s.state) end
   ||case when buys then jsonb_build_object('supplier',b.supplier,'cost',b.cost,'cost_net',b.cost_net,'bill',b.bill) else '{}' end
   ||case when marks and b.milestone is not null then jsonb_build_object('milestone',b.milestone) else '{}' end
   ||case when b.place is null then '{}' else jsonb_build_object('place',b.place) end
   ||case when b.reservation is null then '{}' else public.project_entry_booking(w,b.reservation,b.at_time,b.minutes) end order by b.ordinality),'[]')
  into answer from unnest(page) with ordinality b cross join lateral (select states->>b.id::text state) s;
 return jsonb_build_object('entries',answer,'next',next,'total',in_all)
  ||case when marks and op='dated' and whole_days and after is null then jsonb_build_object('milestones',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'project',m.project,
     'title',m.title,'due',m.due,'state',public.project_milestone_state(m)) order by m.due,m.created_datetime,m.id),'[]') from public.project_milestones m
    where m.workspace_id=w and m.due between first_date and final_date and m.archived_on is null)) else '{}' end
  -- what each supplier asked last for an hour, on whatever project: a new time of theirs begins with it
  ||case when buys and op='entries' and after is null then jsonb_build_object('last_costs',(select coalesce(jsonb_object_agg(l.supplier,l.cost_net),'{}')
    from (select distinct on (b.supplier) b.supplier,b.cost_net from public.project_entries b
     where b.workspace_id=w and b.kind='Time' and b.supplier is not null and b.cost_net is not null and b.review is null
     order by b.supplier,b.day desc,coalesce(b.at_time,'infinity'),b.id) l)) else '{}' end;
end $function$;

-- A project keeps the two facts when they are sent, and leaves them alone when they are not.
-- restates 1438: 11 of 223 lines change
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects; n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries; me public.members;
 mark public.project_milestones; -- the milestone the work is for
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 zone_name text; last_day date;
 booked jsonb := '{}'; -- the day, the hour and the length a reserved place gives its event
 state text; -- how far a time or a sale is; other kinds have none
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
begin
 -- a member's own time has rules of its own; whoever may invoice goes on below, also when they are on the team, unless they record time
 -- without a word of its price, as the page of a member does: that is their own time like everybody's
 if op in ('mine','submit','withdraw') or (op in ('add','remove') and not public.has_permission(w,'issueInvoices'))
  or (op='add' and data->>'kind'='Time' and not data ?| array['sell','worker','supplier','milestone']
   and public.has_permission(w,'recordProjectTime') and public.feature_effective(w,'projectTime')) then
  return public.project_member_time(w,op,data);
 end if;
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','projects','entries','dated','draft','overview','milestones') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   -- an entry whose line was taken out of its draft names no draft: an app that knows no state offers it again too
   'entries',(select coalesce(jsonb_agg((case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end)-'invoice_line'-'review'-'event'-'reservation'-'milestone'||case when b.reservation is null then '{}' else public.project_entry_booking(w,b.reservation,b.at_time,b.minutes) end||case when s.state is null then '{}'
       when s.state in ('ready','not_billable') then jsonb_build_object('state',s.state,'invoice',null) else jsonb_build_object('state',s.state) end order by day desc,at_time),'[]')
     from public.project_entries b left join public.project_entry_state(w) s on s.entry=b.id where workspace_id=w and (b.supplier is null or buys)
      -- an app that does not ask for them would add these hours up as posted ones
      and (b.review is null or (data->>'states')::boolean)));
 elsif op in ('projects','entries','dated') then
  return public.project_book_part(w,op,data);
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='milestones' then
  return public.project_milestone_list(w,(data->>'project')::uuid);
 elsif op='set_milestone' then
  return public.project_set_milestone(w,data,buys);
 elsif op='documents' then -- not for an assistant, who reads none of these documents elsewhere: command_actor refused them above
  return public.project_documents(w,(data->>'project')::uuid);
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id,lead,supply,vat_rate_id,cost_budget,place_country,place_vat_reviewed) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid,
   (data->>'lead')::uuid,data->>'supply',(data->>'vat_rate_id')::uuid,(data->>'cost_budget')::numeric,
   nullif(public.eu_country_code(data->>'place_country'),''),(data->>'place_vat_reviewed')::boolean)
   on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another project'); end if;
  return public.command_request_end(w,asked,'{}');
 elsif op='update' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  select * into p from public.freelance_projects where workspace_id=w and id=key_id for update;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  -- the project as this save leaves it: what every app sends, and of the newer facts only those that were sent
  n:=p;
  n.customer:=(data->>'customer')::uuid; n.title:=data->>'title'; n.category:=nullif(btrim(data->>'category'),'');
  n.category_id:=nullif(data->>'category_id','')::uuid; n.starts:=(data->>'starts')::date; n.ends:=(data->>'ends')::date;
  n.hours:=(data->>'hours')::numeric; n.budget:=(data->>'budget')::numeric;
  if data ? 'lead' then n.lead:=(data->>'lead')::uuid; end if;
  if data ? 'supply' then n.supply:=data->>'supply'; end if;
  if data ? 'vat_rate_id' then n.vat_rate_id:=(data->>'vat_rate_id')::uuid; end if;
  if data ? 'cost_budget' then n.cost_budget:=(data->>'cost_budget')::numeric; end if;
  if data ? 'place_country' then n.place_country:=nullif(public.eu_country_code(data->>'place_country'),''); end if;
  -- what was said of the VAT there was said of that country, that customer and that kind of service: another one is judged anew
  if data ? 'place_vat_reviewed' then n.place_vat_reviewed:=(data->>'place_vat_reviewed')::boolean;
  elsif (n.place_country,n.customer,n.supply) is distinct from (p.place_country,p.customer,p.supply) then n.place_vat_reviewed:=null; end if;
  if seen<>p.revision then
   -- a category is kept under its name in the list: one that was typed stands there with its id, one that was picked with its label
   if n.category_id=p.category_id or (n.category_id is null and lower(n.category)=lower(btrim(p.category))) then
    n.category_id:=p.category_id; n.category:=p.category;
   end if;
   if p.revision=seen+1 and n is not distinct from p then return jsonb_build_object('replayed',true,'revision',p.revision); end if;
   raise exception 'the project changed' using errcode = 'DK409', detail = '{"reason": "project_changed"}';
  end if;
  update public.freelance_projects set customer=n.customer,title=n.title,category=n.category,category_id=n.category_id,starts=n.starts,ends=n.ends,
   hours=n.hours,budget=n.budget,lead=n.lead,supply=n.supply,vat_rate_id=n.vat_rate_id,cost_budget=n.cost_budget,
   place_country=n.place_country,place_vat_reviewed=n.place_vat_reviewed,revision=revision+1
   where id=p.id returning * into p;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return case when seen is null then '{}' else jsonb_build_object('revision',p.revision) end;
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 -- a request that was answered before the project was closed gets its answer again
 if p.closed_on is not null and (op in ('add','convert','rate','invoice','bill') or op='set_billable' and (data->>'billable')::boolean)
   and not exists(select from public.command_request r where r.workspace_id=w and r.request_id=coalesce(asked,(data->>'request_id')::uuid)) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed');
 end if;
 if op in ('close_project','reopen_project') then
  if (p.closed_on is null)=(op='reopen_project') then return '{"replayed": true}'; end if; -- the first day stays
  if op='close_project' then
   last_day:=coalesce((data->>'day')::date,public.workspace_today(w));
   if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
   perform public.refuse('DKG11', jsonb_build_object('field','project','reason','open_work','ready',o.ready,'in_review',o.in_review,'awaiting',o.awaiting)
     -- a price nobody accepted yet has no line that would keep the project open; said only where there is one
     ||case when o.milestones>0 then jsonb_build_object('milestones',o.milestones) else '{}' end, 'work is still to be invoiced')
    from (select count(*) filter (where s.state='ready') ready,count(*) filter (where s.state='in_review') in_review,
      count(*) filter (where s.state='awaiting') awaiting,(select count(*) from public.project_milestones m where m.workspace_id=w and m.project=p.id
       and m.amount is not null and public.project_milestone_state(m)='awaiting' and public.feature_effective(w,'projectMilestones')) milestones
      from public.project_entry_state(w,p.id) s) o
    where o.ready+o.in_review+o.awaiting+o.milestones>0;
  end if;
  update public.freelance_projects set closed_on=last_day where id=p.id; -- not a new revision: it is no change of what the form shows
  return '{}';
 end if;
 if op='invoice' then
  return public.project_invoice_entries(w,op,data,p,buys);
 end if;
 if op in ('add','convert') then
  if sid is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time' returning * into e;
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if op='add' and data->>'reservation' is not null then
   booked:=public.project_booking_times(w,data);
   -- the booking stands on the project already: no second event is made of it
   if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
  elsif e.reservation is not null then booked:=jsonb_build_object('reservation',e.reservation,'day',e.day,'at_time',e.at_time,'minutes',e.minutes,'member',e.worker); end if;
  if data->>'milestone' is not null then mark:=public.project_milestone_named(w,p.id,(data->>'milestone')::uuid);
  -- an event keeps its milestone when it becomes time, also where the app knows none
  elsif op='convert' and not data ? 'milestone' then select * into mark from public.project_milestones m where m.workspace_id=w and m.id=e.milestone; end if;
  data:=data||(booked-'member'); -- what was sent beside a booking counts for nothing
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,(booked->>'member')::uuid,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net,quantity,unit,item,variant,reservation,milestone,billable,place)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid,(booked->>'reservation')::uuid,mark.id,
    public.project_milestone_bills(mark,data->>'kind',(data->>'extra')::boolean),nullif(btrim(data->>'place'),''))
   on conflict do nothing returning * into e;
  if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  select timezone into strict zone_name from public.workspaces where id=w;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  return public.command_request_end(w,asked,'{}');
 end if;
 if op='remove' and not exists(select from public.project_entries where workspace_id=w and project=p.id and id=key_id) then
  return '{"replayed": true}'; -- somebody already took it out
 end if;
 select * into strict e from public.project_entries where workspace_id=w and project=p.id and id=key_id for update;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('assign','done','reopen') then
  if e.kind<>'Event' then perform public.refuse('DKG11', '{"field": "id", "reason": "not_an_event"}'::jsonb, 'not an event'); end if;
  if op='assign' then
   if not data ? 'worker' then perform public.refuse('DKG11', '{"field": "worker", "reason": "missing"}'::jsonb, 'a worker, or nobody, is required'); end if;
   -- first what stands already: a request sent again finds its own answer, also after the event was done or the member left
   if wid is not distinct from e.worker then return '{"replayed": true}'; end if;
   if e.done_on is not null then perform public.refuse('DKG11', '{"field": "id", "reason": "done"}'::jsonb, 'the event is done'); end if;
   if data ? 'expected_worker' and (data->>'expected_worker')::uuid is distinct from e.worker then
    raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}';
   end if;
   if wid is not null and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
   update public.project_entries set worker=wid where id=e.id; return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id; return '{}';
 end if;
 if op='rate' then
  -- what an hour of this member is invoiced at from now on: what they recorded before keeps the price it was recorded with
  if e.kind<>'Partner' or e.worker is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_a_member"}'::jsonb, 'not a member of the team'); end if;
  if not data ? 'sell' then perform public.refuse('DKG11', '{"field": "sell", "reason": "missing"}'::jsonb, 'a rate, or none, is required'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Partner','label','rate','day',e.day,'minutes',1,'worker',e.worker,'sell',data->'sell'));
  if e.sell is not distinct from (data->>'sell')::numeric then return '{"replayed": true}'; end if;
  update public.project_entries set sell=(data->>'sell')::numeric where id=e.id;
  return '{}';
 end if;
 if op in ('remove','set_billable','bill') then state:=(select s.state from public.project_entry_state(w,p.id) s where s.entry=e.id); end if;
 -- time that nobody accepted is not work of the project yet; the member's returned time may only be taken out
 if state='awaiting' or (state='returned' and op<>'remove') then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the time was not accepted');
 end if;
 if op='set_billable' then
  if state is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_billable_kind"}'::jsonb, 'only time and sales are invoiced'); end if;
  if data->>'billable' is null then perform public.refuse('DKG11', '{"field": "billable", "reason": "missing"}'::jsonb, 'billable or not is required'); end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  update public.project_entries set billable=not e.billable where id=e.id; return '{}';
 end if;
 if op='remove' then perform public.project_milestone_line_kept(e); end if;
 if op='remove' and e.bill is null and coalesce(state,'ready') in ('ready','not_billable','returned') then
  delete from public.project_entries where id=e.id; return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 return public.project_invoice_entries(w,op,data,p,buys);
end $function$;

-- The lines of a draft carry the two facts of the project while the building stands abroad.
-- restates 1438: 6 of 106 lines change
CREATE OR REPLACE FUNCTION public.project_invoice_entries(w uuid, op text, data jsonb, p freelance_projects, buys boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
 asked uuid := case when op='invoice' then (data->>'request_id')::uuid end;
 -- the same choice is the same request, in whatever order it was sent
 chosen uuid[] := case when op='bill' then array[(data->>'id')::uuid]
  else array(select distinct x::uuid from jsonb_array_elements_text(data->'entries') x order by 1) end;
 sold uuid[]; -- those of them that go on the draft
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 taxed boolean := (select coalesce(vat_regime,'not_subject')<>'not_subject' from public.workspaces where id=w);
 -- the building of the project where it stands in another country than the one this customer is invoiced from, as the issuer compares them
 abroad text := case when p.supply='property' and public.eu_country_code(p.place_country)<>public.eu_country_code(public.member_issuer_country(w,p.customer))
  then nullif(p.place_country,'') end;
 kept jsonb;
 wrong jsonb;
 days jsonb;
 draft_lines jsonb;
 line_ids jsonb;
 last_day date;
 sale jsonb;
 work record;
 bill public.purchase_documents;
 bills jsonb := '[]';
begin
 if op='bill' then
  sold:=array(select s.entry from public.project_entry_state(w,p.id) s where s.entry=any(chosen) and s.state='ready');
 else
  if asked is not null then kept:=public.command_request_begin(w,asked,'project_invoice',md5(p.id::text||case when data ? 'entries' then chosen::text else '' end)); end if;
  if kept is not null then
   sale:=public.project_draft_answer(w,(kept->>'draft_id')::uuid);
   if sale is null then perform public.refuse('DKG11', '{"field": "draft", "reason": "unknown"}'::jsonb, 'the draft is gone'); end if;
   return sale||case when buys then jsonb_build_object('bills',coalesce(kept->'bills','[]')) else '{}' end||'{"replayed": true}';
  end if;
  if cardinality(chosen)>100 then perform public.refuse('DKG11', '{"field": "entries", "reason": "too_many", "most": 100}'::jsonb, 'an invoice takes a hundred lines'); end if;
  if data ? 'entries' then
   -- who may not manage purchases learns of a supplier's work that it is one, not how far it is
   select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',c.id,'state',t.state,'draft',case when t.state in ('in_review','invoiced') then x.invoice end)) order by c.id)
    into wrong
    from unnest(chosen) c(id) left join public.project_entries x on x.workspace_id=w and x.project=p.id and x.id=c.id
     left join public.project_entry_state(w,p.id) s on s.entry=x.id
     cross join lateral (select case when s.state is null then 'unknown' when x.supplier is not null and not buys then 'supplier' else s.state end state) t
    where t.state<>'ready';
   if wrong is not null then perform public.refuse('DKG11', jsonb_build_object('field','entries','reason','not_ready','entries',wrong), 'not every entry is ready to invoice'); end if;
  else
   chosen:=array(select x.id from public.project_entries x join public.project_entry_state(w,p.id) s on s.entry=x.id
    where x.workspace_id=w and s.state='ready' and (x.supplier is null or buys) order by x.day,x.id limit 100);
  end if;
  if cardinality(chosen)=0 then perform public.refuse('DKG11', '{"field": "entries", "reason": "none_open"}'::jsonb, 'nothing open to invoice'); end if;
  sold:=chosen;
 end if;
 if cardinality(sold)>0 then
  -- the time first, then the sales, each as it was done; an item with a rate of its own keeps it, else the project's holds
  with entry as materialized (
   select x.*,gen_random_uuid() line,r.rate,coalesce(x.unit,i.inventory_unit,'piece') sold_in
    from public.project_entries x left join public.services i on i.workspace_id=w and i.id=x.item
     cross join lateral (select coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id'),p.vat_rate_id) rate) r
    where x.workspace_id=w and x.id=any(sold)
  ), percent as (
   select r.id rate,public.vat_rate_percent_at(r.id,e.day) percent,min(e.day) first_day from entry e
    cross join lateral (select coalesce(e.rate,public.workspace_default_vat_rate_id(w)) id) r where taxed group by 1,2
  )
  select (select jsonb_agg(distinct first_day order by first_day) from percent where rate in (select rate from percent group by rate having count(percent)>1)),
    jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id',e.line,'description',p.title||' · '||e.label,
     'quantity',(case when e.kind='Time' then round(e.minutes/60.0,6) else coalesce(e.quantity,1) end)::text,
     'unit_price',round(e.sell,greatest(digits,scale(trim_scale(e.sell))))::text,'basis','net','base_quantity','1',
     'supply',case when e.item is null then coalesce(p.supply,'general') else 'goods' end,
     'place_country',case when e.item is null then abroad end,'place_vat_reviewed',case when e.item is null and abroad is not null then coalesce(p.place_vat_reviewed,false) end,
     'sells',case when e.kind='Time' or e.id=public.project_milestone_line_id(e.milestone) then 'service' end,'item_id',e.item,'variant_id',e.variant,'vat_rate_id',e.rate,
     'unit',case when e.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
      when e.sold_in='piece' then '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb
      else jsonb_build_object('code',e.sold_in,'label',e.sold_in,'un_ece_code',
       coalesce((select u.un_ece_code from public.workspace_units u where u.workspace_id=w and u.code=e.sold_in),'')) end))
     order by e.kind desc,e.day,e.at_time nulls last,e.id),
    jsonb_object_agg(e.id,e.line),max(e.day)
   into days,draft_lines,line_ids,last_day from entry e;
  if days is not null then perform public.refuse('DKG11', jsonb_build_object('field','entries','reason','mixed_rates','days',days), 'the VAT rate changed between these days'); end if;
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,last_day,null,'','',draft_lines);
  update public.project_entries x set invoice=(sale->>'draft_id')::uuid,invoice_line=(line_ids->>x.id::text)::uuid where x.workspace_id=w and x.id=any(sold);
 end if;
 if buys and (op='bill' or coalesce((data->>'bills')::boolean,true)) then
  for work in select x.supplier,min(x.day) first_day,max(x.day) last_day,
    jsonb_agg(public.project_bill_line(p.title,x) order by x.kind desc,x.day,x.at_time nulls last,x.id) lines
    from public.project_entries x where x.workspace_id=w and x.id=any(chosen) and x.supplier is not null and x.bill is null group by x.supplier order by x.supplier loop
   -- the supplier's open draft with work of this project, while a bill has room; one in another currency is not ours to add to
   select d.* into bill from public.purchase_documents d where op='invoice' and d.workspace_id=w and d.supplier_id=work.supplier and d.kind='bill' and d.state='draft'
     and d.currency=(select currency_code from public.workspaces where id=w)
     and exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.bill=d.id)
     and (select count(*) from public.purchase_lines l where l.workspace_id=w and l.purchase_id=d.id)+jsonb_array_length(work.lines)<=200
    order by d.created_datetime desc,d.id limit 1 for update;
   -- saving a bill writes its head and all its lines anew, so what stands is sent again as it is
   kept:=public.save_purchase_draft_v1(w,gen_random_uuid(),bill.revision,case when bill.id is null then '{"kind": "bill"}' else to_jsonb(bill) end
    ||jsonb_build_object('purchase_id',bill.id,'supplier_id',work.supplier,
     'service_from',least(bill.service_from,work.first_day),'service_to',greatest(bill.service_to,work.last_day),
     'lines',coalesce((select jsonb_agg(to_jsonb(l)-case when l.supply is null then 'supply' else '' end order by l.line_no)
       from public.purchase_lines l where l.workspace_id=w and l.purchase_id=bill.id),'[]')||work.lines));
   update public.project_entries x set bill=(kept->>'purchase_id')::uuid where x.workspace_id=w and x.id=any(chosen) and x.supplier=work.supplier and x.bill is null;
   bills:=bills||jsonb_build_array(kept->'purchase_id');
  end loop;
 end if;
 if op='bill' then return '{}'; end if;
 if asked is not null then perform public.command_request_end(w,asked,jsonb_build_object('draft_id',sale->'draft_id','bills',bills)); end if;
 return public.project_draft_answer(w,(sale->>'draft_id')::uuid)||case when buys then jsonb_build_object('bills',bills) else '{}' end;
end $function$;

-- The issuer judges work on a building abroad by the rule above and freezes the country on the line.
-- restates 1265: 33 of 318 lines change
CREATE OR REPLACE FUNCTION public.standalone_invoice_issue_core(p_workspace_id uuid, p_actor members, p_draft standalone_invoice_drafts)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the issue instant, signed as its date (verify_invoice_signature reads issued_at::date), as 1043 does
  v_issued timestamptz := now();
  v_ws public.workspaces;
  v_subject public.members;
  v_site public.sites;
  v_buyer jsonb;
  v_tp date;
  v_zero text;
  v_regime text;
  v_treatment text;
  v_treatment_reason text;
  v_capacity text;
  v_seller_country text;
  v_buyer_country text;
  v_gate jsonb;
  v_default_rate uuid;
  v_rate uuid;
  v_pct numeric;
  v_cat text;
  v_supply text;
  v_in jsonb;
  v_out jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_missing text[] := '{}';
  v_idx integer := 0;
  v_total bigint := 0;
  v_vat_totals jsonb;
  v_parties jsonb;
  v_essentials text[];
  v_issuer_name text;
  v_number text;
  v_id uuid;
  v_signature text;
  v_capacity_unknown boolean;
  v_reverse_charge boolean;
  v_goods jsonb;
  v_rentals jsonb;
  v_place text; -- the other country the building of a line stands in; null at home and where nothing was said
  v_place_vat text;
begin
  if p_draft.status <> 'draft' then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_closed';
  end if;
  if not public.invoice_issuing_enabled(p_workspace_id, 'full') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  v_subject := public.standalone_invoice_subject(p_workspace_id, p_draft.subject_member_id);
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');

  if p_draft.service_date is null then v_missing := v_missing || 'service_date'::text; end if;
  if p_draft.due_on is null then v_missing := v_missing || 'due_on'::text;
  elsif p_draft.due_on < public.workspace_today(p_workspace_id) then v_missing := v_missing || 'due_on_before_issue'::text;
  elsif p_draft.due_on > public.workspace_today(p_workspace_id) + 365 then v_missing := v_missing || 'due_on_too_far'::text; end if;
  if jsonb_array_length(p_draft.lines) = 0 then v_missing := v_missing || 'lines'::text; end if;
  if jsonb_array_length(p_draft.lines) > 100 then v_missing := v_missing || 'lines_too_many'::text; end if;
  if v_ws.currency_code is null or v_ws.currency_code !~ '^[A-Z]{3}$' then
    v_missing := v_missing || 'currency'::text;
  end if;
  -- a seller that adds sales tax to net amounts is not supported by this producer
  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);
  v_gate := public.issuing_gate_on(v_seller_country, public.workspace_today(p_workspace_id));
  if coalesce(v_gate ->> 'tax_system', 'vat') = 'sales_tax'
     and coalesce((v_gate ->> 'supported')::boolean, false)
     and public.feature_effective(p_workspace_id, 'salesTax') then
    v_missing := v_missing || 'sales_tax_unsupported'::text;
  end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  v_tp := least(p_draft.service_date, public.workspace_today(p_workspace_id));
  v_zero := public.vat_zero_category(p_workspace_id, v_regime, v_tp);
  v_buyer := public.standalone_invoice_buyer(p_workspace_id, v_subject.id);
  v_treatment := coalesce(v_buyer ->> 'vat_treatment', 'auto');
  v_treatment_reason := coalesce(v_buyer ->> 'tax_exemption_reason', '');
  v_buyer_country := coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code);
  v_site := public.document_site_for_member(v_subject.id);
  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);
  v_capacity := coalesce(public.invoice_legal_snapshot(
                  p_workspace_id, v_subject.id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown');
  select r.id into v_default_rate from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active
   order by r.valid_from desc limit 1;

  v_rentals := public.rental_charge_lines(p_workspace_id, v_subject.id, p_draft.lines);
  if jsonb_array_length(v_rentals -> 'missing') > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01',
      detail = array_to_string(array(select jsonb_array_elements_text(v_rentals -> 'missing')), ',');
  end if;
  for v_in in select e from jsonb_array_elements(v_rentals -> 'lines') e loop
    v_idx := v_idx + 1;
    v_supply := coalesce(v_in ->> 'supply', '');
    v_pct := 0;
    -- #4433: a goods line names a stock item of this business; it leaves stock when the invoice is issued
    if v_supply = 'goods' then
      v_goods := public.standalone_invoice_goods_input(p_workspace_id, v_in, v_idx, v_seller_country,
                                                       v_buyer_country, v_treatment);
      if jsonb_array_length(v_goods -> 'missing') > 0 then
        v_missing := v_missing || array(select jsonb_array_elements_text(v_goods -> 'missing'));
        continue;
      end if;
      v_in := v_goods -> 'input';
    end if;
    if v_regime <> 'not_subject' and nullif(v_in ->> 'reservation_charge_id', '') is not null then
      -- a rental keeps the rate it was charged with
      v_pct := (v_in ->> 'vat_percent')::numeric;
    elsif v_regime <> 'not_subject' then
      begin
        v_rate := coalesce((v_in ->> 'vat_rate_id')::uuid, v_default_rate);
      exception when invalid_text_representation then v_rate := null; end;
      if v_rate is null or not exists (select 1 from public.vat_rates r
                                        where r.id = v_rate and r.workspace_id = p_workspace_id) then
        v_missing := v_missing || ('line_' || v_idx || '_vat_rate');
        continue;
      end if;
      v_pct := public.vat_rate_percent_at(v_rate, v_tp);
      if v_pct is null then
        v_missing := v_missing || ('line_' || v_idx || '_vat_rate');
        continue;
      end if;
    end if;
    v_cat := case when v_supply in ('general', 'property', 'goods') then
                public.supply_vat_category_for(
                  p_workspace_id, v_tp, v_treatment,
                  case when v_supply = 'goods' then 'general' else v_supply end, v_regime, v_seller_country,
                  v_buyer_country, v_capacity,
                  coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true))
              else '' end;
    -- work on a building is taxed where the building stands: abroad that is not this seller's VAT, and nobody guesses whose it is
    v_place := case when v_supply = 'property' then nullif(public.eu_country_code(v_in ->> 'place_country'), '') end;
    if v_place = public.eu_country_code(v_seller_country) then v_place := null; end if;
    if v_place is not null then
      v_place_vat := public.building_vat_category(v_treatment, v_regime, v_seller_country, v_place, public.country_known(v_place, 'postal'),
                                                  coalesce(v_in ->> 'place_vat_reviewed', '') = 'true', v_capacity);
      if v_place_vat like 'place%' then
        v_missing := v_missing || ('line_' || v_idx || '_' || v_place_vat);
        continue;
      end if;
      if v_place_vat <> '' then v_cat := v_place_vat; end if;
      -- where nothing is asked, a word that is no country is not frozen as one
      if not public.country_known(v_place, 'postal') then v_place := null; end if;
    end if;
    if v_cat <> '' then v_pct := 0; end if;
    v_out := public.standalone_invoice_line_v1(
      case when v_supply = 'goods' then v_in || jsonb_build_object('supply', 'general') else v_in end, v_idx, v_ws.currency_code, v_pct,
      case when v_cat <> '' then v_cat when v_pct > 0 then 'S' else v_zero end, v_tp);
    if jsonb_array_length(v_out -> 'missing') > 0 then
      v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
    else
      if v_supply = 'goods' then
        v_out := jsonb_set(v_out, '{line}', public.standalone_invoice_goods_mark(v_out -> 'line', v_in));
      end if;
      if nullif(v_in ->> 'reservation_charge_id', '') is not null then
        v_out := jsonb_set(jsonb_set(v_out, '{line,commercial,reservation_charge_id}', v_in -> 'reservation_charge_id'),
                           '{line,text}', v_in -> 'text');
      end if;
      if v_place is not null then
        v_out := jsonb_set(v_out, '{line,commercial,place_country}', to_jsonb(v_place));
      end if;
      if p_draft.deposit_quote_id is not null then
        v_out := jsonb_set(v_out, '{line,commercial,deposit}', jsonb_build_object('role', 'asked', 'for', v_in #>> '{deposit,for}'));
      end if;
      v_lines := v_lines || jsonb_build_array(v_out -> 'line');
      v_total := v_total + (v_out #>> '{line,amount_cents}')::bigint;
    end if;
  end loop;
  -- the paid deposit of the quote behind this invoice, below zero after the draft's own lines
  v_out := public.standalone_invoice_deposit_lines(p_draft, case when cardinality(v_missing) = 0 then v_lines end, v_ws.currency_code);
  v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
  v_lines := v_lines || (v_out -> 'lines');
  v_total := v_total + coalesce((select sum((l ->> 'amount_cents')::bigint) from jsonb_array_elements(v_out -> 'lines') l), 0)::bigint;
  if v_total > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;
  if v_total <= 0 and cardinality(v_missing) = 0 then v_missing := v_missing || 'total_not_positive'::text; end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  -- a building abroad is no service of the EC sales list: the check of the buyer's number is asked for the other lines alone
  v_reverse_charge := exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' = 'AE'
                                and l #>> '{commercial,place_country}' is null);
  v_capacity_unknown :=
        v_capacity not in ('business', 'consumer')
    and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
    and v_regime = 'vat_registered'
    and public.eu_country_code(v_buyer_country) <> public.eu_country_code(v_seller_country)
    and exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'supply' = 'general');

  -- the breakdown is the sum of the frozen line amounts, per rate and category
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net, v_tp)
         || case when g.cat = 'E' and g.pct = 0 and v_regime = 'vat_registered'
                      and v_treatment in ('auto', 'domestic')
                      and public.vat_zero_exemption_reason(p_workspace_id, v_tp) <> ''
                 then jsonb_build_object('exemption_reason',
                        public.vat_zero_exemption_reason(p_workspace_id, v_tp))
                 else '{}'::jsonb end
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;

  v_parties := jsonb_build_object(
    'seller', jsonb_build_object(
      'name', v_ws.name,
      'site', coalesce(v_site.name, ''),
      'site_id', v_site.id,
      'site_default', coalesce(v_site.is_default, true),
      'street', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.street
                       else coalesce(nullif(v_ws.street, ''), coalesce(v_ws.address, '')) end,
      'city', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.city else coalesce(v_ws.city, '') end,
      'postal_code', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.postal_code else coalesce(v_ws.postal_code, '') end,
      'country', case when v_site.id is not null and not v_site.is_default and v_site.country_code <> '' then v_site.country_code else v_ws.country_code end,
      'vat_id', case when v_site.id is not null and not v_site.is_default and v_site.vat_id <> '' then v_site.vat_id else coalesce(v_ws.vat_id, '') end,
      'legal_id', case when v_site.id is not null and not v_site.is_default and v_site.legal_id <> '' then v_site.legal_id else coalesce(v_ws.legal_id, '') end,
      'vat_regime', v_regime,
      'tax_exemption_reason',
        case when v_site.id is not null and not v_site.is_default and v_site.tax_exemption_reason <> '' then v_site.tax_exemption_reason
             else coalesce(v_ws.tax_exemption_reason, '') end)
      || public.workspace_einvoice_address(p_workspace_id)
      -- #4736: an invoice made from a sales order names the order's reference (BT-14)
      || coalesce((select jsonb_build_object('order', o.reference) from public.customer_orders o
                    where o.workspace_id = p_workspace_id and o.id = p_draft.origin_order_id and o.reference is not null),
                  '{}'::jsonb),
    'buyer', (v_buyer || jsonb_build_object(
      'reference', left(btrim(coalesce(p_draft.buyer_reference, '')), 120),
      'order', left(btrim(coalesce(p_draft.purchase_order, '')), 120)))
      || public.member_einvoice_address(v_subject.id));

  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);
  if v_capacity_unknown then v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text); end if;
  -- the business has judged the VAT of its buildings abroad line by line, and their reason is the law's own: what the totals ask about
  -- a category stays asked only where another line has it too
  if v_treatment not in ('reverse_charge', 'export', 'exempt')
     and exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' in ('AE', 'G') and l #>> '{commercial,place_country}' is not null)
     and not exists (select 1 from jsonb_array_elements(v_lines) l where l #>> '{commercial,place_country}' is null
                      and (l ->> 'vat_category' = 'G' or (l ->> 'vat_category' = 'E' and public.vat_zero_exemption_reason(p_workspace_id, v_tp) = ''))) then
    v_essentials := array_remove(v_essentials, 'exemption_reason'::text);
    if not v_reverse_charge then v_essentials := array_remove(v_essentials, 'vat_treatment_unreviewed'::text); end if;
  end if;
  if public.feature_effective(p_workspace_id, 'viesVerification')
     and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
     and v_reverse_charge
     and not exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' in ('G', 'E')
                       and l #>> '{commercial,place_country}' is null) then
    v_essentials := array_remove(v_essentials, 'vat_treatment_unreviewed'::text);
    if not public.member_vies_verified(v_subject.id, coalesce(v_buyer ->> 'vat_id', '')) then
      v_essentials := array_append(v_essentials, 'vies_unverified'::text);
    end if;
  end if;
  -- the workspace's policy may send this amount for approval: not bypassed here
  if public.validation_requires(p_workspace_id, 'invoice_issue', v_total::int) then
    v_essentials := array_append(v_essentials, 'approval_required'::text);
  end if;
  if cardinality(v_essentials) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_essentials, ',');
  end if;

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- a guest who buys has no profile here: the business issues to them in its own name, never an invoice without an issuer
  if not found then
    v_issuer_name := v_ws.name;
  end if;
  v_number := public.next_document_number(p_workspace_id, 'invoice');
  v_id := gen_random_uuid();
  -- #4162: a line an integer reader cannot state truly carries its measure in its legacy label, in the language and
  -- format locale this invoice is frozen in (0753)
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_subject.id, v_parties, v_issued));
  -- the signature of algorithm 7, over the same facts; a standalone invoice has no period
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_subject.id::text,
      v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
      case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name,
      null::text, v_lines::text, v_total::text, v_ws.currency_code,
      v_issued::date::text, '', '', '',
      v_parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');

  perform set_config('deskilo.document_terms', coalesce(p_draft.payment_term_profile_id::text, ''), true);
  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, payment_method)
  values
    (v_id, p_workspace_id, v_subject.id, p_actor.id, v_number, null,
     p_draft.service_date::text, v_lines, v_total::int, v_ws.currency_code,
     v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name, v_signature,
     null, '', null, v_parties, v_vat_totals,
     'full', 7, 'standalone', p_draft.service_date, p_draft.due_on, p_draft.payment_method);
  perform set_config('deskilo.document_terms', '', true);
  update public.reservation_charges c set invoice_id = v_id
   where c.workspace_id = p_workspace_id
     and c.id in (select (l #>> '{commercial,reservation_charge_id}')::uuid from jsonb_array_elements(v_lines) l);
  update public.standalone_invoice_drafts
     set status = 'issued', issued_invoice_id = v_id
   where id = p_draft.id;
  return v_id;
end $function$;

-- Whether an invoice line is work on a building abroad without VAT. A line with the seller's own VAT, or one whose treatment was set by hand
-- to something else, stays in the boxes of the return.
create function public.invoice_line_abroad(p_line jsonb) returns boolean language sql immutable set search_path = public
as $function$
  select coalesce(p_line ->> 'vat_category', '') in ('AE', 'G') and coalesce(p_line #>> '{commercial,place_country}', '') <> ''
$function$;
revoke execute on function public.invoice_line_abroad(jsonb) from public, anon, authenticated;

-- The VAT return keeps work on buildings abroad apart: its rows have the category 'abroad', which no box of any country reads, because it
-- is taxed where the building stands and each tax office asks for it in another place.
-- restates 1412: 24 of 364 lines change
CREATE OR REPLACE FUNCTION public.vat_return_parts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint, at_delivery boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare
  v_tz text;
  v_country text;
  v_legal jsonb;
  v_zero text;
  v_option text;
  v_ws_rule text;
  v_ws_backstop text;
  v_rule text;
  v_backstop text;
  v_policy record;
  inv record;
  ins record;
  v_rates numeric[];
  v_abroad boolean[]; -- whether the group is work on buildings abroad, which stands in no box
  v_cats text[];
  v_gross bigint[];
  v_net bigint[];
  v_total bigint;
  v_mag bigint;
  v_issued date;
  v_pay_on date[];
  v_pay_cents bigint[];
  v_want_on date[];
  v_want_cents bigint[];
  v_on date[];
  v_cents bigint[];
  v_left bigint;
  v_take bigint;
  v_stop date;
  v_day date;
  v_month text[];
  v_widest int;
  v_received bigint;
  v_complete boolean;
  v_cum bigint[];
  v_prev_g bigint[];
  v_prev_n bigint[];
  v_placed bigint;
  v_target bigint;
  v_cnet bigint;
  v_g bigint;
  v_n bigint;
  v_frozen text;
  v_rest bigint; -- the document without its goods
  due record;
  i int;
  k int;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC'),
         upper(btrim(coalesce(w.country_code, ''))),
         coalesce(w.invoice_legal, '{}'::jsonb),
         case w.vat_regime when 'vat_registered' then 'S'
                           when 'exempt' then 'E' else 'O' end
    into v_tz, v_country, v_legal, v_zero
    from public.workspaces w where w.id = p_workspace_id;
  if not found then return; end if;
  -- InvoiceLegal.fromJson: the stored option, else the #896 key.
  v_option := case
    when v_legal ->> 'vat_tax_point' in ('standard', 'invoice', 'cash')
      then v_legal ->> 'vat_tax_point'
    when v_legal ->> 'vat_exigibility' = 'invoice' then 'invoice'
    when v_legal ->> 'vat_exigibility' = 'payment' then 'cash'
  end;
  select b.rule, b.backstop into v_ws_rule, v_ws_backstop
    from public.vat_tax_point_basis(v_country, v_option) b;

  for inv in
    with shares as materialized (
      -- each invoice's part of every payment of its grouping, credits included; never what was paid above the total
      select h.payer_id, h.invoice_id, array_agg(h.paid_at order by h."position") as pay_at, array_agg(h.cents order by h."position") as pay_cents
        from public.invoice_payment_shares(p_workspace_id) h where h.grouped and h.cents > 0 group by 1, 2
    ), settled as (
      -- allocateSettlementPayment: a confirmed settlement payment pays
      -- its sources in the snapshot's order, each up to what it owes.
      select s.id as sid, s.issued_at as s_issued, m.matched_at, e.n,
             nullif(e.v ->> 'invoice_id', '')::uuid as src,
             coalesce((e.v ->> 'total_cents')::numeric::bigint, 0) as owed,
             m.paid_cents
        from public.invoices s
        join public.invoice_matches m on m.invoice_id = s.id
             and m.status <> 'pending'
        cross join lateral jsonb_array_elements(
             case when jsonb_typeof(s.settles) = 'array' then s.settles
                  else '[]'::jsonb end) with ordinality e(v, n)
       where s.workspace_id = p_workspace_id and s.kind = 'settlement'
         and s.voided_at is null
    ), allocated as (
      select st.*,
             least(st.owed, st.paid_cents - coalesce(sum(greatest(st.owed, 0))
               over (partition by st.sid order by st.n
                     rows between unbounded preceding and 1 preceding), 0)) as take
        from settled st
    ), alloc as (
      -- The oldest settlement wins a source two of them name, as the
      -- view's newest-first walk leaves it.
      select distinct on (a.src) a.src, a.take, a.matched_at, a.sid
        from allocated a
       where a.src is not null and a.owed > 0 and a.take > 0
       order by a.src, a.s_issued asc, a.sid desc
    )
    select i.id, i.issued_at, i.period, i.lines, i.total_cents,
           case when jsonb_typeof(i.vat_totals) = 'array' then i.vat_totals
                else '[]'::jsonb end as vat_totals,
           i.legal_snapshot, i.credit_of_invoice_id,
           coalesce(al.take, m.paid_cents) as paid,
           coalesce(al.matched_at, m.matched_at) as matched_at,
           shares.pay_at, shares.pay_cents,
           (al.src is not null or (m.id is not null and m.status <> 'pending'))
             as has_payment
      from public.invoices i
      left join public.invoice_matches m on m.invoice_id = i.id
      left join alloc al on al.src = i.id
      left join shares on shares.payer_id = al.sid and shares.invoice_id = al.src
     where i.workspace_id = p_workspace_id
       and i.kind <> 'settlement'
       and i.voided_at is null
     order by i.issued_at, i.id
  loop
    -- Gross and per-line net per rate, the rates highest first.
    select array_agg(x.r order by x.r desc, x.a), array_agg(x.g order by x.r desc, x.a),
           array_agg(x.n order by x.r desc, x.a), array_agg(x.a order by x.r desc, x.a)
      into v_rates, v_gross, v_net, v_abroad
      from (select coalesce((l ->> 'vat_percent')::numeric, 0) as r, public.invoice_line_abroad(l) as a,
                   sum((l ->> 'amount_cents')::numeric::bigint)::bigint as g,
                   sum(public.invoice_line_net_cents(l))::bigint as n
              from jsonb_array_elements(
                     case when jsonb_typeof(inv.lines) = 'array' then inv.lines
                          else '[]'::jsonb end) l
             group by 1, 2) x;
    continue when v_rates is null;
    v_cats := '{}';
    for k in 1 .. array_length(v_rates, 1) loop
      v_cats := array_append(v_cats, case when v_abroad[k] then 'abroad' else coalesce(
        (select t ->> 'category' from jsonb_array_elements(inv.vat_totals) t
          where (t ->> 'percent')::numeric = v_rates[k] and coalesce(t ->> 'category', '') <> ''
            -- beside work abroad the total of the same rate may be that work's own: only a category of the other lines counts
            and (not true = any (v_abroad) or exists (
                  select 1 from jsonb_array_elements(inv.lines) l
                   where l ->> 'vat_category' = t ->> 'category' and coalesce((l ->> 'vat_percent')::numeric, 0) = v_rates[k]
                     and not public.invoice_line_abroad(l))) limit 1),
        case when v_rates[k] > 0 then 'S' else v_zero end) end);
    end loop;

    v_total := 0;
    for k in 1 .. array_length(v_rates, 1) loop v_total := v_total + v_gross[k]; end loop;
    v_mag := abs(v_total);
    v_issued := (inv.issued_at at time zone v_tz)::date;
    v_rest := v_total;
    -- goods fall due whole on their day; what is left of each rate is dated below
    if inv.legal_snapshot ->> 'vat_exigibility_goods' = 'delivery' then
      for due in
        select g.due_on as d, g.percent as pct, g.gross_cents as gross, g.net_cents as net
          -- materials of work abroad are part of that work, so they are dated with it
          from public.vat_goods_due((select jsonb_agg(l order by o) from jsonb_array_elements(inv.lines) with ordinality t(l, o)
                                      where not public.invoice_line_abroad(l)), v_issued, inv.total_cents < 0 or inv.credit_of_invoice_id is not null) g
      loop
        k := array_position(v_rates, due.pct);
        v_gross[k] := v_gross[k] - due.gross;
        v_net[k] := v_net[k] - due.net;
        v_rest := v_rest - due.gross;
        continue when due.d < p_start or due.d > p_end or (due.gross = 0 and due.net = 0);
        invoice_id := inv.id;
        tax_point := due.d;
        percent := trim_scale(due.pct);
        category := v_cats[k];
        credit_note := inv.total_cents < 0;
        gross_cents := due.gross;
        net_cents := due.net;
        at_delivery := true;
        return next;
      end loop;
    end if;

    -- The basis the invoice froze (frozenTaxPointBasis): the printed
    -- exigibility wins over the workspace's current choice.
    v_rule := v_ws_rule;
    v_backstop := v_ws_backstop;
    v_frozen := inv.legal_snapshot ->> 'vat_exigibility';
    select * into v_policy
      from public.vat_tax_point_policy(coalesce(inv.legal_snapshot ->> 'seller_country', ''));
    if v_frozen = 'payment' and v_rule <> 'receipt' then
      v_rule := 'receipt';
      v_backstop := v_policy.cash_backstop;
    elsif v_frozen = 'invoice' and v_rule = 'receipt' then
      v_rule := case when v_policy.standard = 'receipt' then 'invoice'
                     else v_policy.standard end;
      v_backstop := 'none';
    end if;

    -- paymentsOf: the instalments recorded one by one, capped at the
    -- confirmed aggregate; the aggregate alone when there are none.
    v_pay_on := '{}';
    v_pay_cents := '{}';
    if inv.has_payment then
      v_left := inv.paid;
      i := 0;
      for ins in
        select p.matched_at, p.amount_cents::bigint as cents
          from (select x.invoice_id, x.matched_at, x.amount_cents, x.id from public.invoice_match_payments x
                 where x.invoice_id = inv.id
                union all
                select r.invoice_id, r.paid_at, r.amount_cents, r.id from public.credit_note_refunds r
                 where r.invoice_id = inv.id and r.status = 'confirmed') p
         where p.invoice_id = inv.id
         order by p.matched_at, p.id
      loop
        i := i + 1;
        exit when v_left <= 0;
        v_take := least(ins.cents, v_left);
        if v_take > 0 then
          v_pay_on := v_pay_on || (ins.matched_at at time zone v_tz)::date;
          v_pay_cents := v_pay_cents || v_take;
        end if;
        v_left := v_left - v_take;
      end loop;
      if i = 0 and inv.paid > 0 then
        v_pay_on := array[(inv.matched_at at time zone v_tz)::date];
        v_pay_cents := array[inv.paid::bigint];
      end if;
      -- An invoice of a grouping has no payment of its own: its part of each payment of the grouping, on that day.
      if i = 0 and inv.pay_at is not null then
        select array_agg((u.at at time zone v_tz)::date order by u.o), array_agg(u.cents order by u.o)
          into v_pay_on, v_pay_cents
          from unnest(inv.pay_at, inv.pay_cents) with ordinality u(at, cents, o);
      end if;
      -- The payments in day order.
      select coalesce(array_agg(d order by d, o), '{}'),
             coalesce(array_agg(c order by d, o), '{}')
        into v_pay_on, v_pay_cents
        from unnest(v_pay_on, v_pay_cents) with ordinality u(d, c, o);
    end if;

    -- _portions: what each rule asks for, then put() over it.
    v_want_on := '{}';
    v_want_cents := '{}';   -- null = whatever is left
    if inv.total_cents < 0 and v_rule <> 'receipt' then
      v_rule := 'invoice';  -- a credit note is due when issued
    end if;
    if v_mag = 0 then
      v_on := array[v_issued];
      v_cents := array[0::bigint];
    else
      if v_rule = 'invoice' then
        v_want_on := array[v_issued];
        v_want_cents := array[null::bigint];
      elsif v_rule = 'receipt' then
        v_stop := null;
        if inv.total_cents >= 0 and v_backstop = 'end_of_following_year' then
          v_month := regexp_match(coalesce(inv.period, ''), '^(\d{4})-(\d{2})');
          v_day := case when v_month is not null
                         and v_month[2]::int between 1 and 12
                        then (make_date(v_month[1]::int, v_month[2]::int, 1)
                              + make_interval(months => 1) - make_interval(days => 1))::date
                        else v_issued end;
          v_stop := make_date(extract(year from v_day)::int + 1, 12, 31);
        elsif inv.total_cents >= 0 and v_backstop = 'one_year_after_issue' then
          v_stop := make_date(extract(year from v_issued)::int + 1,
                              extract(month from v_issued)::int, 1)
                    + (extract(day from v_issued)::int - 1);
        end if;
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          v_want_on := v_want_on || case when v_stop is not null and v_pay_on[k] > v_stop
                                          then v_stop else v_pay_on[k] end;
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        if v_stop is not null then
          v_want_on := v_want_on || v_stop;
          v_want_cents := v_want_cents || null::bigint;
        end if;
      elsif v_rule = 'service_period' then
        v_month := regexp_match(coalesce(inv.period, ''), '^(\d{4})-(\d{2})');
        v_stop := case when v_month is not null and v_month[2]::int between 1 and 12
                       then (make_date(v_month[1]::int, v_month[2]::int, 1)
                             + make_interval(months => 1) - make_interval(days => 1))::date
                       else v_issued end;
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          exit when v_pay_on[k] >= v_stop;
          v_want_on := v_want_on || v_pay_on[k];
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        v_want_on := v_want_on || v_stop;
        v_want_cents := v_want_cents || null::bigint;
      else -- earlier_of
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          exit when v_pay_on[k] >= v_issued;
          v_want_on := v_want_on || v_pay_on[k];
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        v_want_on := v_want_on || v_issued;
        v_want_cents := v_want_cents || null::bigint;
      end if;
      v_on := '{}';
      v_cents := '{}';
      v_left := v_mag;
      for k in 1 .. coalesce(array_length(v_want_on, 1), 0) loop
        v_take := case when v_want_cents[k] is null then v_left
                       else least(v_want_cents[k], v_left) end;
        continue when v_take <= 0;
        i := coalesce(array_length(v_on, 1), 0);
        if i > 0 and v_on[i] = v_want_on[k] then
          v_cents[i] := v_cents[i] + v_take;
        else
          v_on := v_on || v_want_on[k];
          v_cents := v_cents || v_take;
        end if;
        v_left := v_left - v_take;
      end loop;
    end if;

    -- _slices: each portion over the rates, cumulatively; the rounding
    -- remainder of a step goes to the widest rate.
    v_widest := 1;
    for k in 2 .. array_length(v_rates, 1) loop
      if abs(v_gross[k]) > abs(v_gross[v_widest]) then v_widest := k; end if;
    end loop;
    v_prev_g := array_fill(0::bigint, array[array_length(v_rates, 1)]);
    v_prev_n := v_prev_g;
    v_received := 0;
    for i in 1 .. coalesce(array_length(v_on, 1), 0) loop
      v_received := v_received + v_cents[i];
      v_complete := v_mag = 0 or v_received >= v_mag;
      if v_complete then
        v_cum := v_gross;
      else
        v_cum := v_gross;
        v_placed := 0;
        for k in 1 .. array_length(v_rates, 1) loop
          v_cum[k] := round(v_gross[k]::numeric * v_received / v_mag)::bigint;
          v_placed := v_placed + v_cum[k];
        end loop;
        v_target := round(v_rest::numeric * v_received / v_mag)::bigint;
        v_cum[v_widest] := v_cum[v_widest] + (v_target - v_placed);
      end if;
      for k in 1 .. array_length(v_rates, 1) loop
        v_cnet := case when v_complete then v_net[k]
                       else public.vat_split_net(v_cum[k], v_rates[k]) end;
        v_g := v_cum[k] - v_prev_g[k];
        v_n := v_cnet - v_prev_n[k];
        v_prev_g[k] := v_cum[k];
        v_prev_n[k] := v_cnet;
        continue when v_g = 0 and v_n = 0;
        continue when v_on[i] < p_start or v_on[i] > p_end;
        invoice_id := inv.id;
        tax_point := v_on[i];
        percent := trim_scale(v_rates[k]);
        category := v_cats[k];
        credit_note := inv.total_cents < 0;
        gross_cents := v_g;
        net_cents := v_n;
        at_delivery := false;
        return next;
      end loop;
    end loop;
  end loop;
end;
$function$;

-- The totals of a return leave that work out, as they leave out the tax on purchases from abroad.
-- restates 0605: 2 of 126 lines change
CREATE OR REPLACE FUNCTION public.vat_return_summary(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(lines jsonb, total_net_cents integer, total_vat_cents integer, invoice_count integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with a as (
    select * from public.vat_return_lines(p_workspace_id, p_start, p_end)
  ), ac as (
    -- every row of the return with the taxes it is made of (ord null: none known)
    select a.direction, a.correction, a.corrects, a.percent, a.category,
           a.invoice_id, a.net_cents, k.ord, k.scheme, k.authority, k.cpercent, k.tax
      from a
      left join lateral (
        select o.ord, o.c ->> 'scheme' as scheme, o.c ->> 'authority' as authority,
               (o.c ->> 'percent')::numeric as cpercent,
               round((o.c ->> 'tax_cents')::numeric * a.net_cents
                     / nullif((t.t ->> 'net_cents')::numeric, 0))::bigint as tax
          from public.invoices i
          cross join lateral jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) t(t)
          cross join lateral jsonb_array_elements(coalesce(t.t -> 'components', '[]'::jsonb))
               with ordinality o(c, ord)
         where a.direction = 'output' and i.id = a.invoice_id
           and (t.t ->> 'percent')::numeric = a.percent
           and coalesce(t.t ->> 'category', 'S') = a.category
        union all
        select o.ord, o.c ->> 'scheme', o.c ->> 'authority', (o.c ->> 'percent')::numeric,
               (o.c ->> 'tax_cents')::bigint
          from public.workspaces w
          cross join lateral jsonb_array_elements(coalesce(
                 public.vat_components_entry(w.country_code, a.percent,
                                             round((a.gross_cents - a.net_cents) * 100.0 / a.percent)::bigint,
                                             a.gross_cents - a.net_cents, p_end) -> 'components', '[]'::jsonb))
               with ordinality o(c, ord)
         where a.direction = 'input' and w.id = p_workspace_id
      ) k on true
  ), l as (
    select a.direction, a.correction, a.corrects, a.percent, a.category,
           sum(a.gross_cents)::bigint as gross, sum(a.net_cents)::bigint as net,
           count(distinct a.invoice_id)::int as n
      from a group by a.direction, a.correction, a.corrects, a.percent, a.category
  ), cg as (
    select ac.direction, ac.correction, ac.corrects, ac.percent, ac.category,
           ac.ord, ac.scheme, ac.authority, ac.cpercent, sum(ac.tax)::bigint as tax
      from ac where ac.ord is not null
     group by ac.direction, ac.correction, ac.corrects, ac.percent, ac.category,
              ac.ord, ac.scheme, ac.authority, ac.cpercent
  ), miss as (
    select ac.direction, ac.correction, ac.corrects, ac.percent, ac.category
      from ac where ac.ord is null
     group by ac.direction, ac.correction, ac.corrects, ac.percent, ac.category
  ), op as (
    -- The part of a taxed sale that is an exempt letting the seller opted
    -- to tax (CH art. 22 MWSTG: the bare letting frozen on the invoice,
    -- taxed): its rows' base in the share the property lines have of the
    -- invoice's lines at that rate.
    select a.correction, a.corrects, a.percent,
           sum(round(a.net_cents * s.share))::bigint as opted
      from a
      join public.invoices i on i.id = a.invoice_id
      cross join lateral (
        select sum((x.l ->> 'amount_cents')::numeric)
                 filter (where coalesce(x.l ->> 'supply', 'property') <> 'general')
               / nullif(sum((x.l ->> 'amount_cents')::numeric), 0) as share
          from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array'
                                         then i.lines else '[]'::jsonb end) x(l)
         where coalesce((x.l ->> 'vat_percent')::numeric, 0) = a.percent
      ) s
     where a.direction = 'output' and a.category = 'S'
       and coalesce((i.legal_snapshot #>> '{land_taxation,bare_letting}')::boolean, false)
     group by a.correction, a.corrects, a.percent
  ), j as (
    select l.*, d.period_start as c_start, d.period_end as c_end
      from l left join public.vat_declarations d on d.id = l.corrects
  )
  select coalesce((select jsonb_agg(
                     jsonb_build_object(
                       'percent', j.percent, 'category', j.category,
                       'gross_cents', j.gross, 'net_cents', j.net,
                       'vat_cents', j.gross - j.net, 'invoice_count', j.n)
                     || case when j.direction = 'input'
                          then jsonb_build_object('direction', 'input')
                          else '{}'::jsonb end
                     || coalesce((
                          select jsonb_build_object('opted_net_cents', o.opted)
                            from op o
                           where j.direction = 'output' and j.category = 'S' and o.opted <> 0
                             and (o.correction, o.corrects, o.percent)
                                 is not distinct from (j.correction, j.corrects, j.percent)
                        ), '{}'::jsonb)
                     || case when j.correction then jsonb_build_object(
                          'correction', true, 'corrects', j.corrects,
                          'corrects_start', j.c_start, 'corrects_end', j.c_end)
                        else '{}'::jsonb end
                     || coalesce((
                          select case when count(*) = 0 then null else jsonb_build_object('components', jsonb_agg(
                                   jsonb_build_object(
                                     'scheme', g.scheme, 'authority', g.authority,
                                     'percent', g.cpercent, 'base_cents', j.net,
                                     'tax_cents', case when g.ord = g.last_ord
                                       then (j.gross - j.net) - g.prior else g.tax end)
                                   order by g.ord)) end
                            from (
                              select x.*, max(x.ord) over () as last_ord,
                                     coalesce(sum(x.tax) over (order by x.ord
                                       rows between unbounded preceding and 1 preceding), 0) as prior
                                from cg x
                               where (x.direction, x.correction, x.corrects, x.percent, x.category)
                                     is not distinct from
                                     (j.direction, j.correction, j.corrects, j.percent, j.category)
                            ) g
                           where not exists (select 1 from miss m
                                              where (m.direction, m.correction, m.corrects, m.percent, m.category)
                                                    is not distinct from
                                                    (j.direction, j.correction, j.corrects, j.percent, j.category))
                        ), '{}'::jsonb)
                   order by j.direction desc, j.correction, j.c_start,
                            j.percent desc, j.category)
                     from j), '[]'::jsonb),
         coalesce((select sum(l.net) from l
                    where l.direction = 'output' and l.category not in ('acquisition', 'abroad')), 0)::int,
         coalesce((select sum(case when l.direction = 'output' then l.gross - l.net
                                   else l.net - l.gross end) from l), 0)::int,
         (select count(distinct a.invoice_id) from a
           where a.direction = 'output' and a.category not in ('acquisition', 'abroad'))::int;
$function$;

-- who may call them stays as it was
revoke execute on function public.vat_return_parts(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.vat_return_summary(uuid, date, date) from public, anon;
revoke execute on function public.project_fields_check(uuid, text, jsonb) from public, anon;
revoke execute on function public.project_book_part(uuid, text, jsonb) from public, anon;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;
revoke execute on function public.project_invoice_entries(uuid, text, jsonb, public.freelance_projects, boolean) from public, anon;
revoke execute on function public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts) from public, anon;

select public.set_deskilo_schema_version(1446);
