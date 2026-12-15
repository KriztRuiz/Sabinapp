"use server";

import { createClient } from "@/lib/supabase/server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

async function requireAdminReviewPermission() {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/auth/login");
  }

  const { data: canReview } = await supabase.rpc("has_permission", {
    permission_key: "admin.review_businesses",
  });

  if (!canReview) {
    redirect("/dashboard");
  }

  return { supabase, user };
}


async function requireAdminReportsPermission() {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/auth/login");
  }

  const { data: canManageReports } = await supabase.rpc("has_permission", {
    permission_key: "admin.manage_reports",
  });

  if (!canManageReports) {
    redirect("/dashboard");
  }

  return { supabase, user };
}

function getReportId(formData: FormData) {
  const reportId = String(formData.get("reportId") ?? "").trim();

  if (!reportId) {
    throw new Error("No se recibió el reporte.");
  }

  return reportId;
}

function getAdminNotes(formData: FormData) {
  return String(formData.get("adminNotes") ?? "").trim();
}

function getHiddenReason(formData: FormData) {
  return String(formData.get("hiddenReason") ?? "").trim();
}

function redirectAdminReportsMessage(section: "resenas" | "comentarios", message: string) {
  redirect(
    `/dashboard/admin/negocios/${section}?message=${encodeURIComponent(message)}`,
  );
}

function redirectAdminReportsError(section: "resenas" | "comentarios", message: string) {
  redirect(
    `/dashboard/admin/negocios/${section}?error=${encodeURIComponent(message)}`,
  );
}

function revalidateReviewReportPaths(slug: string | null) {
  revalidatePath("/dashboard/admin/negocios", "layout");

  if (slug) {
    revalidatePath(`/negocio/${slug}`);
  }
}


function revalidateNewsCommentReportPaths() {
  revalidatePath("/dashboard/admin/negocios", "layout");
  revalidatePath("/noticias");
}

function getBusinessId(formData: FormData) {
  const businessId = String(formData.get("businessId") ?? "").trim();

  if (!businessId) {
    throw new Error("No se recibió el negocio.");
  }

  return businessId;
}

function revalidateBusinessPaths(slug: string | null) {
  revalidatePath("/dashboard/admin/negocios", "layout");
  revalidatePath("/");
  revalidatePath("/negocios");
  revalidatePath("/productos");

  if (slug) {
    revalidatePath(`/negocio/${slug}`);
  }
}

export async function approveBusinessForReview(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status, expires_at, is_adult_content")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  if (business.status !== "pending_review") {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Solo%20se%20pueden%20aprobar%20negocios%20pendientes%20de%20revision",
    );
  }

  const { data: approvedBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "approve" })
    .maybeSingle();

  if (error || !approvedBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20aprobar%20el%20negocio",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Negocio%20aprobado");
}

export async function rejectBusinessForReview(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);
  const rejectionReason = String(formData.get("rejectionReason") ?? "").trim();

  if (rejectionReason.length < 10 || rejectionReason.length > 1000) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=El%20motivo%20de%20rechazo%20debe%20tener%20entre%2010%20y%201000%20caracteres",
    );
  }

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  const rejectableStatuses = ["pending_review", "approved"];

  if (!rejectableStatuses.includes(String(business.status))) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Solo%20se%20pueden%20rechazar%20negocios%20en%20revision%20o%20aprobados",
    );
  }

  const { data: rejectedBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "reject", p_reason: rejectionReason })
    .maybeSingle();

  if (error || !rejectedBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20rechazar%20el%20negocio",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Negocio%20rechazado");
}

export async function hideBusinessFromPublic(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  if (business.status !== "published") {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Solo%20se%20pueden%20ocultar%20negocios%20publicados",
    );
  }

  const { data: hiddenBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "hide" })
    .maybeSingle();

  if (error || !hiddenBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20ocultar%20el%20negocio",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Negocio%20ocultado");
}

export async function publishApprovedBusiness(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status, approved_at, approved_by, is_adult_content, expires_at")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  if (business.status !== "approved") {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Solo%20se%20pueden%20publicar%20negocios%20aprobados",
    );
  }

  const now = new Date().toISOString();

  const isExpired = business.expires_at
    ? new Date(business.expires_at).getTime() < new Date(now).getTime()
    : false;

  if (isExpired) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Extiende%20la%20vigencia%20antes%20de%20publicar%20el%20negocio",
    );
  }

  const { data: publishedBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "publish" })
    .maybeSingle();

  if (error || !publishedBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20publicar%20el%20negocio",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Negocio%20publicado");
}

export async function extendBusinessExpiration(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);
  const daysValue = Number(formData.get("days") ?? 30);
  const allowedDays = [30, 90, 180, 365];

  const days = allowedDays.includes(daysValue) ? daysValue : 30;

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, starts_at")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  const { data: extendedBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "extend", p_days: days })
    .maybeSingle();

  if (error || !extendedBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20extender%20la%20vigencia",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Vigencia%20actualizada");
}

export async function restoreHiddenBusinessToPublic(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status, expires_at, is_adult_content")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  if (business.status !== "hidden") {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Solo%20se%20pueden%20restaurar%20negocios%20ocultos",
    );
  }

  const isExpired = business.expires_at
    ? new Date(business.expires_at).getTime() < Date.now()
    : false;

  if (isExpired) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Extiende%20la%20vigencia%20antes%20de%20volver%20a%20mostrar%20este%20negocio",
    );
  }

  const { data: restoredBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "restore" })
    .maybeSingle();

  if (error || !restoredBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20volver%20a%20mostrar%20el%20negocio",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Negocio%20visible%20nuevamente");
}

export async function archiveBusinessFromAdmin(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status, expires_at")
    .eq("id", businessId)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20encontro%20el%20negocio",
    );
  }

  const archivableStatuses = ["hidden", "rejected", "expired"];
  const isPublishedExpired =
    business.status === "published" &&
    business.expires_at &&
    new Date(business.expires_at).getTime() < Date.now();

  if (
    !archivableStatuses.includes(String(business.status)) &&
    !isPublishedExpired
  ) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=Solo%20se%20pueden%20archivar%20negocios%20ocultos%2C%20rechazados%20o%20vencidos",
    );
  }

  const { data: archivedBusiness, error } = await supabase
    .rpc("admin_manage_business", { p_business_id: businessId, p_action: "archive" })
    .maybeSingle();

  if (error || !archivedBusiness) {
    redirect(
      "/dashboard/admin/negocios/por-estado?error=No%20se%20pudo%20archivar%20el%20negocio",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect("/dashboard/admin/negocios/por-estado?message=Negocio%20archivado");
}


async function manageBusinessSuspension(formData: FormData, action: "suspend" | "unsuspend") {
  const { supabase } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);
  const reason = String(formData.get("suspensionReason") ?? "").trim();
  const base = "/dashboard/admin/negocios/por-estado";

  if (reason.length < 10 || reason.length > 1000) {
    redirect(base + "?error=" + encodeURIComponent("El motivo debe tener entre 10 y 1000 caracteres."));
  }

  const { data, error } = await supabase
    .rpc("admin_manage_business", {
      p_business_id: businessId,
      p_action: action,
      p_reason: reason,
    })
    .single()
    .overrideTypes<{ id: string; slug: string; status: string }, { merge: false }>();

  if (error || !data) {
    redirect(base + "?error=" + encodeURIComponent(action === "suspend" ? "No se pudo suspender el negocio." : "No se pudo levantar la suspensión. Revisa los datos mínimos del negocio."));
  }

  revalidateBusinessPaths(data.slug);
  revalidatePath("/dashboard");
  revalidatePath("/dashboard/negocios");
  revalidatePath(`/dashboard/negocios/${businessId}/edit`);
  redirect(base + "?message=" + encodeURIComponent(action === "suspend" ? "Negocio suspendido." : "Suspensión levantada. El negocio requiere una nueva revisión."));
}

export async function suspendBusinessFromAdmin(formData: FormData) {
  return manageBusinessSuspension(formData, "suspend");
}

export async function unsuspendBusinessFromAdmin(formData: FormData) {
  return manageBusinessSuspension(formData, "unsuspend");
}

function getChangeEventId(formData: FormData) {
  const changeEventId = String(formData.get("changeEventId") ?? "").trim();

  if (!changeEventId) {
    throw new Error("No se recibió el cambio.");
  }

  return changeEventId;
}

export async function markBusinessChangeEventSeen(formData: FormData) {
  const { supabase, user } = await requireAdminReviewPermission();
  const changeEventId = getChangeEventId(formData);
  const now = new Date().toISOString();

  const { error } = await supabase
    .from("business_change_events")
    .update({
      review_status: "seen",
      seen_at: now,
      seen_by: user.id,
    })
    .eq("id", changeEventId)
    .eq("review_status", "unseen");

  if (error) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=No%20se%20pudo%20marcar%20el%20cambio%20como%20visto",
    );
  }

  revalidatePath("/dashboard/admin/negocios", "layout");

  redirect("/dashboard/admin/negocios/cambios?message=Cambio%20marcado%20como%20visto");
}

export async function markAllBusinessChangeEventsSeenForBusiness(
  formData: FormData,
) {
  const { supabase, user } = await requireAdminReviewPermission();
  const businessId = getBusinessId(formData);
  const now = new Date().toISOString();

  const { error } = await supabase
    .from("business_change_events")
    .update({
      review_status: "seen",
      seen_at: now,
      seen_by: user.id,
    })
    .eq("business_id", businessId)
    .eq("review_status", "unseen");

  if (error) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=No%20se%20pudieron%20marcar%20los%20cambios%20como%20vistos",
    );
  }

  revalidatePath("/dashboard/admin/negocios", "layout");

  redirect(
    "/dashboard/admin/negocios/cambios?message=Cambios%20del%20negocio%20marcados%20como%20vistos",
  );
}

export async function sendBusinessChangeBackToReview(formData: FormData) {
  const { supabase } = await requireAdminReviewPermission();
  const changeEventId = getChangeEventId(formData);

  const { data: changeEvent, error: changeEventError } = await supabase
    .from("business_change_events")
    .select("id, business_id, business_slug_snapshot")
    .eq("id", changeEventId)
    .single();

  if (changeEventError || !changeEvent?.business_id) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=No%20se%20encontro%20el%20cambio%20o%20el%20negocio",
    );
  }

  const { data: business, error: businessError } = await supabase
    .rpc("get_admin_businesses")
    .select("id, slug, status, is_published")
    .eq("id", changeEvent.business_id)
    .single();

  if (businessError || !business) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=No%20se%20encontro%20el%20negocio",
    );
  }

  if (business.status !== "published" || !business.is_published) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=Solo%20se%20pueden%20retirar%20y%20revisar%20negocios%20publicados",
    );
  }

  const { data: sentBusinessToReview, error: businessUpdateError } = await supabase
    .rpc("admin_manage_business", { p_business_id: business.id, p_action: "send_to_review" })
    .maybeSingle();

  if (businessUpdateError || !sentBusinessToReview) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=No%20se%20pudo%20mandar%20el%20negocio%20a%20revision",
    );
  }

  revalidateBusinessPaths(business.slug);

  redirect(
    "/dashboard/admin/negocios/cambios?message=Negocio%20retirado%20del%20publico%20y%20enviado%20a%20revision",
  );
}

export async function markAllBusinessChangeEventsSeen() {
  const { supabase, user } = await requireAdminReviewPermission();
  const now = new Date().toISOString();

  const { error } = await supabase
    .from("business_change_events")
    .update({
      review_status: "seen",
      seen_at: now,
      seen_by: user.id,
    })
    .eq("review_status", "unseen");

  if (error) {
    redirect(
      "/dashboard/admin/negocios/cambios?error=No%20se%20pudieron%20marcar%20todos%20los%20cambios%20como%20vistos",
    );
  }

  revalidatePath("/dashboard/admin/negocios", "layout");

  redirect(
    "/dashboard/admin/negocios/cambios?message=Todos%20los%20cambios%20pendientes%20fueron%20marcados%20como%20vistos",
  );
}


type CommunityModerationAction = "mark_in_review" | "resolve" | "reject" | "close" | "hide_content";

async function manageCommunityReport(formData: FormData, target: "review" | "news_comment", action: CommunityModerationAction, successMessage: string) {
  const { supabase } = await requireAdminReportsPermission();
  const section = target === "review" ? "resenas" : "comentarios";
  const notes = action === "hide_content" ? getHiddenReason(formData) : action === "mark_in_review" ? "" : getAdminNotes(formData);
  if (notes.length > 1000 || (action === "hide_content" && notes.length < 10)) {
    redirectAdminReportsError(section, "El motivo de ocultamiento debe tener entre 10 y 1000 caracteres; las notas no pueden superar 1000.");
  }
  const { data, error } = await supabase.rpc("admin_manage_community_report", {
    p_report_id: getReportId(formData),
    p_target_type: target,
    p_action: action,
    p_notes: notes || null,
  });
  if (error || !data) {
    redirectAdminReportsError(section, error?.code === "22023" ? "El reporte ya no est\u00e1 disponible para esta acci\u00f3n o los datos no son v\u00e1lidos." : "No se pudo realizar la operaci\u00f3n. Intenta de nuevo.");
  }
  if (target === "review") {
    revalidateReviewReportPaths(null);
    if (action === "hide_content") revalidatePath("/negocio/[slug]", "page");
  } else {
    revalidateNewsCommentReportPaths();
  }
  redirectAdminReportsMessage(section, successMessage);
}

export async function markReviewReportInReview(formData: FormData) {
  await manageCommunityReport(formData, "review", "mark_in_review", "Reporte marcado en revisi\u00f3n.");
}

export async function resolveReviewReport(formData: FormData) {
  await manageCommunityReport(formData, "review", "resolve", "Reporte resuelto.");
}

export async function rejectReviewReport(formData: FormData) {
  await manageCommunityReport(formData, "review", "reject", "Reporte rechazado.");
}

export async function closeReviewReport(formData: FormData) {
  await manageCommunityReport(formData, "review", "close", "Reporte cerrado.");
}

export async function hideReportedReview(formData: FormData) {
  await manageCommunityReport(formData, "review", "hide_content", "Contenido ocultado y reporte resuelto.");
}

export async function markNewsCommentReportInReview(formData: FormData) {
  await manageCommunityReport(formData, "news_comment", "mark_in_review", "Reporte marcado en revisi\u00f3n.");
}

export async function resolveNewsCommentReport(formData: FormData) {
  await manageCommunityReport(formData, "news_comment", "resolve", "Reporte resuelto.");
}

export async function rejectNewsCommentReport(formData: FormData) {
  await manageCommunityReport(formData, "news_comment", "reject", "Reporte rechazado.");
}

export async function closeNewsCommentReport(formData: FormData) {
  await manageCommunityReport(formData, "news_comment", "close", "Reporte cerrado.");
}

export async function hideReportedNewsComment(formData: FormData) {
  await manageCommunityReport(formData, "news_comment", "hide_content", "Contenido ocultado y reporte resuelto.");
}
