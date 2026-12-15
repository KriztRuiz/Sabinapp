BEGIN;
CREATE OR REPLACE FUNCTION public.is_public_news_eligible(p_news_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $f$
 SELECT EXISTS (SELECT 1 FROM public.local_news n WHERE n.id=p_news_id
 AND n.is_active IS TRUE AND (n.expires_at IS NULL OR n.expires_at >= now())
 AND n.content_classification IN ('general','sensitive'));
$f$;
REVOKE ALL ON FUNCTION public.is_public_news_eligible(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.is_public_news_eligible(uuid) TO anon,authenticated,service_role;
ALTER POLICY local_news_select_active_public ON public.local_news TO anon,authenticated
 USING (public.is_public_news_eligible(id));
ALTER POLICY news_comments_insert_authenticated ON public.news_comments TO authenticated
 WITH CHECK (user_id=auth.uid() AND status='published' AND public.is_profile_complete(auth.uid()) AND public.is_public_news_eligible(news_id));
ALTER POLICY news_comments_select_public_or_owner_or_admin ON public.news_comments TO anon,authenticated
 USING ((status='published' AND public.is_public_news_eligible(news_id)) OR user_id=auth.uid() OR public.has_permission('admin.manage_reports'));
DO $m$
DECLARE f text; d text; pattern text := 'n[.]is_active[[:space:]]*=[[:space:]]*true[[:space:]]+AND[[:space:]]*[(][[:space:]]*n[.]expires_at[[:space:]]+IS[[:space:]]+NULL[[:space:]]+OR[[:space:]]+n[.]expires_at[[:space:]]*>=[[:space:]]*now[(][)][[:space:]]*[)]'; matches integer;
BEGIN
 FOREACH f IN ARRAY ARRAY['public.get_public_news_comments(uuid[])','public.create_my_news_comment(uuid,text)','public.create_my_community_report(text,uuid,uuid,text,text)'] LOOP
 d := pg_get_functiondef(f::regprocedure);
 SELECT count(*) INTO matches FROM regexp_matches(d,pattern,'gi');
 IF matches <> 1 THEN RAISE EXCEPTION 'Unexpected definition: %, matches %',f,matches; END IF;
 EXECUTE regexp_replace(d,pattern,'public.is_public_news_eligible(n.id)','i');
 END LOOP;
END $m$;
NOTIFY pgrst,'reload schema';
COMMIT;