BEGIN;
DO $setup$
DECLARE r uuid;
BEGIN
 INSERT INTO public.privacy_requests(client_request_id,request_kind,description)
 VALUES(gen_random_uuid(),'access','Solicitud sintetica exclusiva de prueba reversible.') RETURNING id INTO r;
 INSERT INTO public.privacy_request_events(request_id,event_kind) VALUES(r,'received');
 PERFORM set_config('sabinapp.audit_privacy_request',r::text,true);
END $setup$;
SET LOCAL ROLE anon;
DO $test$
BEGIN
 IF has_function_privilege(current_user,'public.get_my_privacy_requests(int,int)','EXECUTE')
 OR has_function_privilege(current_user,'public.get_admin_privacy_requests(int,int)','EXECUTE')
 OR has_function_privilege(current_user,'public.create_my_privacy_request(uuid,text,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Anonymous privacy RPC access';
 END IF;
END $test$;
RESET ROLE;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE r uuid:=current_setting('sabinapp.audit_privacy_request')::uuid; blocked boolean;
BEGIN
 IF auth.uid() IS NOT NULL THEN RAISE EXCEPTION 'Unexpected authenticated identity'; END IF;
 IF EXISTS(SELECT 1 FROM public.get_my_privacy_requests()) OR EXISTS(SELECT 1 FROM public.get_admin_privacy_requests())
 OR EXISTS(SELECT 1 FROM public.get_my_privacy_request_events(r)) OR EXISTS(SELECT 1 FROM public.get_admin_privacy_request_events(r)) THEN RAISE EXCEPTION 'Private data visible without identity'; END IF;
 blocked:=false;
 BEGIN PERFORM public.create_my_privacy_request(gen_random_uuid(),'access','Solicitud sintetica no autorizada.'); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unauthenticated request accepted'; END IF;
 blocked:=false;
 BEGIN PERFORM public.triage_privacy_request(r,'review',NULL); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unauthorized triage accepted'; END IF;
 blocked:=false;
 BEGIN PERFORM public.add_my_privacy_request_information(r,'Informacion sintetica no autorizada.'); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unauthorized information accepted'; END IF;
END $test$;
ROLLBACK;