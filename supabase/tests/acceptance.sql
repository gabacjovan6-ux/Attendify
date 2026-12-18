\set ON_ERROR_STOP on
begin;
do $$
declare
 u uuid:=gen_random_uuid(); stranger uuid:=gen_random_uuid(); c uuid; dev uuid:=gen_random_uuid();
 sub uuid:=gen_random_uuid(); meeting uuid:=gen_random_uuid(); sid uuid; ids uuid[]:='{}'; row_data jsonb; batch jsonb:='[]';
 e jsonb; proof text; s jsonb; t jsonb; env jsonb; i integer; original_stamp timestamptz; n int;
begin
 insert into auth.users(id) values(u),(stranger);
 c:=attendify.provision(u,'A. Sample','Northlake Demo','BSIT','2','A','2026-27','1');
 perform set_config('request.jwt.claim.sub',stranger::text,true);
 begin perform public.attendify_snapshot(c,dev); raise exception 'unauthorized read passed'; exception when insufficient_privilege then null; end;
 perform set_config('request.jwt.claim.sub',u::text,true);
 s:=public.attendify_snapshot(c,dev);
 assert jsonb_array_length(public.attendify_classes())=1;
 env:=jsonb_build_object('device',dev,'at',now());
 for i in 1..36 loop
   sid:=gen_random_uuid(); ids:=ids||sid;
   row_data:=jsonb_build_object('id',sid,'name','Sample '||i,'number','DEMO-'||i,'email','demo'||i||'@example.test','program','IT','year_level','2','section','A');
   batch:=batch||jsonb_build_array(row_data);
 end loop;
 e:=env||jsonb_build_object('event',gen_random_uuid(),'kind','import','data',jsonb_build_object('rows',batch));
 perform public.attendify_apply(c,e); perform public.attendify_apply(c,e);
 assert (select count(*) from attendify.students)=36;
 begin perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','student','data',row_data||jsonb_build_object('id',gen_random_uuid()))); raise exception 'duplicate registration passed'; exception when unique_violation then null; end;
 for i in 1..5 loop
   perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','subject','data',jsonb_build_object(
    'id',case when i=1 then sub else gen_random_uuid() end,'code','IT'||i,'name','Subject '||i,'schedule','Mon','academic_year','2026-27','semester','1')));
 end loop;
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','enroll','data',jsonb_build_object('id',sub,'roster',ids[1:35])));
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','session','data',jsonb_build_object('id',meeting,'subject_id',sub,
 'start_at',now(),'end_at',now()+interval '1 hour','day',(now() at time zone 'Asia/Manila')::date,'status','Open','roster',ids[1:35])));
 assert (select count(*) from jsonb_object_keys(public.attendify_cards(c,array[ids[1],ids[2],ids[1],gen_random_uuid()])))=2;
 assert (select count(*) from attendify.qr_tokens)=36;
 assert not exists(select from attendify.audit_logs where action='cards' and details::text like '%AT1.%');
 begin
   update attendify.attendance_sessions set day=day+1 where id=meeting;
   raise exception 'Wrong reporting date accepted';
 exception when check_violation then null; end;
 proof:=public.attendify_cards(c,ids)->>(ids[1]::text);
 t:=jsonb_build_object('id',meeting,'generation',1);
 e:=env||jsonb_build_object('event',gen_random_uuid(),'kind','scan','data',t||jsonb_build_object('student_id',ids[1],'proof',proof));
 begin perform public.attendify_apply(c,jsonb_set(e,'{data,proof}','"wrong"')); raise exception 'invalid proof passed'; exception when raise_exception then if sqlerrm not like 'Invalid, expired%' then raise;end if; end;
 begin perform public.attendify_apply(c,jsonb_set(e,'{data,student_id}',to_jsonb(ids[36]))); raise exception 'wrong roster passed'; exception when raise_exception then if sqlerrm not like 'Student not enrolled%' then raise;end if; end;
 perform public.attendify_apply(c,e);perform public.attendify_apply(c,e);
 assert public.attendify_apply(c,e||jsonb_build_object('event',gen_random_uuid()))->>'duplicate'='true';
 assert (select count(*) from attendify.attendance_records)=1;
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','rotate','data',jsonb_build_object('id',ids[1])));
 begin perform public.attendify_apply(c,e||jsonb_build_object('event',gen_random_uuid())); raise exception 'revoked proof passed'; exception when raise_exception then if sqlerrm not like 'Invalid, expired%' then raise;end if; end;
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','manual','data',t||jsonb_build_object('student_id',ids[2],'status','Excused','version',0,'reason','Approved','session_status','Open')));
 assert not exists(select from attendify.attendance_records where status='Absent');
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','close','data',t));
 assert (select count(*) from attendify.attendance_records where status='Absent')=33;
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','manual','data',t||jsonb_build_object('student_id',ids[3],'status','Present','version',1,'reason','Verified','session_status','Closed')));
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','reopen','data',t||jsonb_build_object('reason','Late arrivals')));
 assert (select count(*) from attendify.attendance_records)=3;
 assert (select count(*) from attendify.attendance_events)=68;
 perform public.attendify_apply(c,env||jsonb_build_object('event',gen_random_uuid(),'kind','archiveStudent','data',jsonb_build_object('id',ids[1],'archived',true)));
 assert public.attendify_cards(c,array[ids[1]])='{}'::jsonb;
 update attendify.qr_tokens set created_at=now()-interval '2 years',expires_at=now()-interval '1 day' where student_id=ids[2];
 assert public.attendify_cards(c,array[ids[2]])='{}'::jsonb;
 s:=public.attendify_snapshot(c,dev);
 assert jsonb_array_length(s->'subjects')=5 and jsonb_array_length(s->'sessions'->0->'roster')=35;
 assert not has_table_privilege('authenticated','attendify.attendance_records','INSERT');
 assert not has_function_privilege('anon','public.attendify_apply(uuid,jsonb)','EXECUTE');
 assert not has_function_privilege('authenticated','attendify.proof(uuid)','EXECUTE');
 assert not has_schema_privilege('authenticated','attendify','USAGE');
 perform set_config('request.jwt.claim.sub',stranger::text,true);
 begin perform public.attendify_apply(c,e); raise exception 'wrong class write passed'; exception when insufficient_privilege then null; end;
end $$;
set local role authenticated;
select public.attendify_classes();
rollback;

-- Substitute a confirmed fictional administrator only inside this disposable test.
begin;
insert into auth.users values('10000000-0000-4000-8000-000000000001','REPLACE-ME@example.test',now());
\ir ../provision-admin.sql
\ir ../verify.sql
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
do $$
declare c uuid:=(public.attendify_classes()->0->>'id')::uuid;
        d uuid:=gen_random_uuid(); obj uuid:=gen_random_uuid(); s jsonb;
begin
 assert c is not null;
 s:=public.attendify_snapshot(c,d);
 assert jsonb_array_length(s->'students')=0;
 perform public.attendify_apply(c,jsonb_build_object('event',gen_random_uuid(),'device',d,'kind','student','at',now(),
  'data',jsonb_build_object('id',obj,'name','Demo','number','0001','email','demo@example.test','program','IT','year_level','2','section','A')));
 assert public.attendify_cards(c,array[obj]) ? obj::text;
 begin perform 1 from attendify.students; raise exception 'Direct student read was allowed'; exception when insufficient_privilege then null; end;
 begin perform attendify.issue(obj,auth.uid()); raise exception 'Direct token issue was allowed'; exception when insufficient_privilege then null; end;
end $$;
rollback;
