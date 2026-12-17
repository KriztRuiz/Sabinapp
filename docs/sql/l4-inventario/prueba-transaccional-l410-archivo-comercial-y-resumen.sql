BEGIN;
DO $test$
DECLARE b uuid:=gen_random_uuid(); blocked boolean:=false; policy_text text:='Texto sintetico de prueba para autorizacion opcional.'; v text:='audit-'||gen_random_uuid()::text;
BEGIN
 INSERT INTO sabinapp_metrics.commercial_monthly_archive(month_start,business_id,event_kind,event_count)
 VALUES ('2026-01-01',b,'business_view',25),('2026-01-01',b,'contact_click',9),('2026-01-01',NULL,'search',41);
 IF (SELECT event_count FROM sabinapp_metrics.commercial_monthly_counts WHERE business_id=b AND event_kind='business_view')<>25 OR (SELECT event_count FROM sabinapp_metrics.commercial_monthly_counts WHERE business_id=b AND event_kind='contact_click')<>9 THEN
 RAISE EXCEPTION 'Commercial archive count mismatch';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM sabinapp_metrics.platform_monthly_counts WHERE month_start='2026-01-01' AND event_kind='search' AND event_count>=41) THEN RAISE EXCEPTION 'Platform count mismatch'; END IF;
 BEGIN INSERT INTO sabinapp_metrics.commercial_monthly_archive(month_start,business_id,event_kind,event_count) VALUES('2026-01-01',b,'search',1); EXCEPTION WHEN check_violation THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Search associated to business'; END IF;
 blocked:=false;
 BEGIN UPDATE sabinapp_metrics.summary_release SET enabled=true WHERE singleton; EXCEPTION WHEN check_violation THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Release enabled without policy'; END IF;
 INSERT INTO sabinapp_metrics.summary_policy_versions(version,consent_text,content_sha256) VALUES(v,policy_text,encode(sha256(convert_to(policy_text,'UTF8')),'hex'));
 blocked:=false;
 BEGIN UPDATE sabinapp_metrics.summary_policy_versions SET consent_text='Otro texto de autorizacion opcional de prueba.' WHERE version=v; EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Policy mutated'; END IF;
 IF sabinapp_metrics.has_current_summary_consent() THEN RAISE EXCEPTION 'Consent granted with no identity'; END IF;
END $test$;
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
 IF auth.uid() IS NOT NULL THEN RAISE EXCEPTION 'Unexpected identity'; END IF;
 IF EXISTS(SELECT 1 FROM public.get_my_personal_summary_status()) THEN RAISE EXCEPTION 'Status visible without identity'; END IF;
 IF EXISTS(SELECT 1 FROM public.get_my_business_metrics(gen_random_uuid())) THEN RAISE EXCEPTION 'Unauthorized business metrics'; END IF;
END $test$;
RESET ROLE;
ROLLBACK;