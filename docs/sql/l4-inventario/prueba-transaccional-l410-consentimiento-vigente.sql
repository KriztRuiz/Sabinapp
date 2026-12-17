BEGIN;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE blocked boolean:=false;
BEGIN
 IF auth.uid() IS NOT NULL THEN RAISE EXCEPTION 'Unexpected identity'; END IF;
 IF EXISTS(SELECT 1 FROM public.get_my_personal_summary_offer()) OR EXISTS(SELECT 1 FROM public.get_my_guardian_summary_offer(gen_random_uuid())) THEN RAISE EXCEPTION 'Offer without session'; END IF;
 IF has_function_privilege(current_user,'public.record_my_personal_summary_choice(text,text,boolean)','EXECUTE') OR has_function_privilege(current_user,'public.record_my_guardian_summary_choice(uuid,text,text,boolean)','EXECUTE') THEN RAISE EXCEPTION 'Legacy consent still executable'; END IF;
 BEGIN PERFORM public.record_my_personal_summary_choice('audit',repeat('0',64),true,gen_random_uuid(),'0'); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unauthenticated grant'; END IF;
 blocked:=false;
 BEGIN PERFORM public.record_my_guardian_summary_choice(gen_random_uuid(),'audit',repeat('0',64),true,gen_random_uuid(),'0'); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unauthenticated guardian grant'; END IF;
END $test$;
RESET ROLE;
ROLLBACK;