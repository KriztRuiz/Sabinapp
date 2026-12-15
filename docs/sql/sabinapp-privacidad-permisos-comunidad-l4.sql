-- I.3G - Ejecutar solo tras confirmar despliegue beta con I.3F.
-- El SQL conserva los permisos de service_role y las RPC autorizadas.
BEGIN;

REVOKE ALL PRIVILEGES ON TABLE public.reviews, public.news_comments, public.reports
FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES (id, business_id, user_id, rating, comment, status,
  hidden_reason, moderated_by, moderated_at, created_at, updated_at)
ON TABLE public.reviews FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES (id, news_id, user_id, comment, status, hidden_reason,
  moderated_by, moderated_at, created_at, updated_at)
ON TABLE public.news_comments FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES (id, reporter_id, target_type, business_id,
  contact_method_id, media_id, item_id, reported_user_id, reason, title,
  description, reporter_contact, status, reviewed_by, reviewed_at,
  admin_notes, created_at, updated_at, review_id, news_comment_id,
  last_moderation_action)
ON TABLE public.reports FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.get_public_profile_labels(uuid[])
FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
  v_role text;
  v_table text;
BEGIN
  FOREACH v_role IN ARRAY ARRAY['anon','authenticated'] LOOP
    FOREACH v_table IN ARRAY ARRAY['public.reviews','public.news_comments','public.reports'] LOOP
      IF has_table_privilege(v_role, v_table, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
         OR has_any_column_privilege(v_role, v_table, 'SELECT,INSERT,UPDATE,REFERENCES') THEN
        RAISE EXCEPTION 'Permisos directos residuales: % %', v_role, v_table;
      END IF;
    END LOOP;
    IF has_function_privilege(v_role, 'public.get_public_profile_labels(uuid[])', 'EXECUTE') THEN
      RAISE EXCEPTION 'Permiso residual en RPC anterior: %', v_role;
    END IF;
    IF NOT has_function_privilege(v_role, 'public.get_public_business_reviews(uuid)', 'EXECUTE')
       OR NOT has_function_privilege(v_role, 'public.get_public_news_comments(uuid[])', 'EXECUTE') THEN
      RAISE EXCEPTION 'Falta RPC publica para %', v_role;
    END IF;
  END LOOP;
END $verify$;

NOTIFY pgrst, 'reload schema';
COMMIT;
