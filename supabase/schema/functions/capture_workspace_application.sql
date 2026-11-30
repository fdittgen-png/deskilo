CREATE OR REPLACE FUNCTION public.capture_workspace_application()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type='member_join' then
    insert into public.workspace_applications(event_id,workspace_id,applicant_user_id)
      select new.id,new.workspace_id,user_id from public.members where id=new.subject_member_id;
  end if;
  return new;
end;
$function$
