CREATE OR REPLACE FUNCTION public.setup_step_drafts_step_known()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if not public.setup_step_catalogue() @> jsonb_build_array(jsonb_build_object('id', new.step)) then
    raise exception 'the setup guide has no step %', coalesce(new.step, '(none)')
      using errcode = '22023';
  end if;
  return new;
end;
$function$
