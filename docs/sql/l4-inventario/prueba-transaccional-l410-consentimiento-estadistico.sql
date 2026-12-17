BEGIN;
DO $test$
DECLARE old_epoch uuid; enabled_epoch uuid; disabled_epoch uuid; v text:='audit-'||gen_random_uuid()::text; t text:='Texto sintetico de prueba de consentimiento opcional.';
BEGIN
 SELECT release_epoch INTO old_epoch FROM sabinapp_metrics.summary_release WHERE singleton;
 INSERT INTO sabinapp_metrics.summary_policy_versions(version,consent_text,content_sha256) VALUES(v,t,encode(sha256(convert_to(t,'UTF8')),'hex'));
 UPDATE sabinapp_metrics.summary_release SET policy_version=v,enabled=true WHERE singleton;
 SELECT release_epoch INTO enabled_epoch FROM sabinapp_metrics.summary_release WHERE singleton;
 IF enabled_epoch=old_epoch OR sabinapp_metrics.has_current_summary_consent() THEN RAISE EXCEPTION 'Release epoch or identity gate failed'; END IF;
 UPDATE sabinapp_metrics.summary_release SET enabled=false WHERE singleton;
 SELECT release_epoch INTO disabled_epoch FROM sabinapp_metrics.summary_release WHERE singleton;
 IF disabled_epoch=enabled_epoch THEN RAISE EXCEPTION 'Disable did not rotate epoch'; END IF;
 UPDATE sabinapp_metrics.summary_release SET enabled=true WHERE singleton;
 IF EXISTS(SELECT 1 FROM sabinapp_metrics.summary_release WHERE release_epoch IN(old_epoch,enabled_epoch,disabled_epoch)) THEN RAISE EXCEPTION 'Prior release reused'; END IF;
END $test$;
SET LOCAL ROLE anon;
DO $test$
BEGIN
 IF has_function_privilege(current_user,'public.get_my_personal_summary_status()','EXECUTE') OR has_function_privilege(current_user,'public.record_my_personal_summary_choice(text,text,boolean)','EXECUTE') OR has_function_privilege(current_user,'public.record_my_guardian_summary_choice(uuid,text,text,boolean)','EXECUTE') OR has_schema_privilege(current_user,'sabinapp_metrics','USAGE') THEN RAISE EXCEPTION 'Anonymous access'; END IF;
END $test$;
RESET ROLE;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE blocked boolean:=false;
BEGIN
 IF auth.uid() IS NOT NULL OR EXISTS(SELECT 1 FROM public.get_my_personal_summary_policy()) OR EXISTS(SELECT 1 FROM public.get_my_personal_summary_status()) THEN RAISE EXCEPTION 'Missing identity gate'; END IF;
 BEGIN PERFORM public.record_my_personal_summary_choice('audit',repeat('0',64),true); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Anonymous grant'; END IF;
 blocked:=false;
 BEGIN PERFORM public.record_my_guardian_summary_choice(gen_random_uuid(),'audit',repeat('0',64),true); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Anonymous guardian grant'; END IF;
 blocked:=false;
 BEGIN PERFORM public.withdraw_my_personal_summary(); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Anonymous withdrawal'; END IF;
 blocked:=false;
 BEGIN PERFORM public.withdraw_my_guardian_summary_choice(gen_random_uuid()); EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Anonymous guardian withdrawal'; END IF;
END $test$;
RESET ROLE;
ROLLBACK;