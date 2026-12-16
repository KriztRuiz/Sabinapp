BEGIN;
DO $setup$
DECLARE u uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); d date:=public.sabinapp_local_date();
BEGIN
 INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 (u,'audit-'||u||'@example.invalid',jsonb_build_object('full_name','Perfil Sintetico','birthdate',(d-interval '13 years')::date::text,'privacy_accepted_at',now()::text)),
 (a,'audit-'||a||'@example.invalid',jsonb_build_object('full_name','Perfil Sintetico','birthdate',(d-interval '18 years')::date::text,'privacy_accepted_at',now()::text));
 PERFORM set_config('sabinapp.audit_minor',u::text,true);
 PERFORM set_config('sabinapp.audit_adult',a::text,true);
END $setup$;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE m uuid:=current_setting('sabinapp.audit_minor')::uuid; a uuid:=current_setting('sabinapp.audit_adult')::uuid;
 b uuid; v_slug text; n uuid; v_review_id uuid; v_comment_id uuid; v_report_id uuid; blocked boolean;
BEGIN
 SELECT biz.id,biz.slug INTO STRICT b,v_slug FROM public.businesses biz WHERE public.is_public_business_eligible(biz.id) AND biz.show_reviews_publicly LIMIT 1;
 SELECT news.id INTO STRICT n FROM public.local_news news WHERE public.is_public_news_eligible(news.id) LIMIT 1;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 IF NOT public.can_publish_my_community_content() OR NOT public.has_permission('reviews.create') OR NOT public.has_permission('coupons.receive') THEN RAISE EXCEPTION 'Adult permission mismatch'; END IF;
 v_review_id:=public.save_my_business_review(b,v_slug,NULL,4,'Resena sintetica de auditoria.');
 v_comment_id:=public.create_my_news_comment(n,'Comentario sintetico de auditoria.');
 IF v_review_id IS NULL OR v_comment_id IS NULL THEN RAISE EXCEPTION 'Adult publication failed'; END IF;
 PERFORM set_config('request.jwt.claim.sub',m::text,true);
 IF NOT public.is_profile_complete(m) OR public.get_my_age_group()<>'minor' OR public.can_publish_my_community_content() OR public.has_permission('reviews.create') OR public.has_permission('coupons.receive') OR public.has_permission('business.create') OR NOT public.has_permission('public.create_reports') THEN RAISE EXCEPTION 'Minor permission mismatch'; END IF;
 blocked:=false;
 BEGIN
 PERFORM public.save_my_business_review(b,v_slug,NULL,4,'Resena sintetica bloqueada.');
 EXCEPTION WHEN insufficient_privilege THEN blocked:=true;
 END;
 IF NOT blocked THEN RAISE EXCEPTION 'Minor review allowed'; END IF;
 blocked:=false;
 BEGIN
 PERFORM public.create_my_news_comment(n,'Comentario sintetico bloqueado.');
 EXCEPTION WHEN insufficient_privilege THEN blocked:=true;
 END;
 IF NOT blocked THEN RAISE EXCEPTION 'Minor comment allowed'; END IF;
 v_report_id:=public.create_my_community_report('review',v_review_id,b,'other','Reporte sintetico de seguridad.');
 IF v_report_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.get_my_community_reports() r WHERE r.id=v_report_id) THEN RAISE EXCEPTION 'Minor safety report blocked'; END IF;
END $test$;
ROLLBACK;