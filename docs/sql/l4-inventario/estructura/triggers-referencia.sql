-- REFERENCIA: no ejecutar en Beta ni produccion.
-- Requiere funciones vigentes, esquema base y revision de dependencias.
-- No incluye DROP ni modificaciones de auth administrado.

CREATE TRIGGER on_auth_user_created_create_profile AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();
CREATE TRIGGER set_business_media_updated_at BEFORE UPDATE ON public.business_media FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER l4_guard_business_member_age BEFORE INSERT OR UPDATE ON public.business_members FOR EACH ROW EXECUTE FUNCTION public.guard_business_member_age();
CREATE TRIGGER set_business_members_updated_at BEFORE UPDATE ON public.business_members FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER normalize_business_review_log_before_insert BEFORE INSERT ON public.business_review_logs FOR EACH ROW EXECUTE FUNCTION public.normalize_business_review_log_before_insert();
CREATE TRIGGER aa_consume_business_notice_acceptance AFTER INSERT ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.consume_business_notice_acceptance();
CREATE TRIGGER aa_guard_business_notice_acceptance BEFORE INSERT ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.guard_business_notice_acceptance();
CREATE TRIGGER normalize_business_before_insert_update BEFORE INSERT OR UPDATE ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.normalize_business_before_save();
CREATE TRIGGER on_business_created_create_defaults AFTER INSERT ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.handle_new_business_defaults();
CREATE TRIGGER set_businesses_updated_at BEFORE UPDATE ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER z_validate_business_temporal_lifecycle BEFORE INSERT OR UPDATE ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.validate_business_temporal_lifecycle();
CREATE TRIGGER zz_prevent_business_creation_request_change BEFORE UPDATE ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.prevent_business_creation_request_change();
CREATE TRIGGER zzzz_enforce_business_created_at BEFORE INSERT OR UPDATE ON public.businesses FOR EACH ROW EXECUTE FUNCTION public.enforce_business_created_at();
CREATE TRIGGER aa_guard_profile_identity_fields BEFORE INSERT OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_identity_fields();
CREATE TRIGGER ab_guard_profile_birthdate BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_birthdate();
CREATE TRIGGER profiles_enforce_integrity BEFORE INSERT OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.enforce_profile_integrity();
CREATE TRIGGER set_profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER audit_user_roles_subadmin AFTER INSERT OR DELETE OR UPDATE OF role_id, is_active ON public.user_roles FOR EACH ROW EXECUTE FUNCTION public.audit_subadmin_role_change();
CREATE TRIGGER l4_guard_privileged_role_age BEFORE INSERT OR UPDATE ON public.user_roles FOR EACH ROW EXECUTE FUNCTION public.guard_privileged_role_age();
CREATE TRIGGER set_user_roles_updated_at BEFORE UPDATE ON public.user_roles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
