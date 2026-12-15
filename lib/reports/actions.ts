"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { requireCompleteProfile } from "@/lib/profiles/require-complete-profile";

const REPORT_REASONS = [
  "incorrect_information",
  "suspicious_content",
  "inappropriate_content",
  "technical_problem",
  "other",
] as const;

type ReportReason = (typeof REPORT_REASONS)[number];

function buildReportRedirect(
  slug: string,
  type: "reviewMessage" | "reviewError",
  message: string,
) {
  return `/negocio/${slug}?${type}=${encodeURIComponent(message)}#opiniones`;
}

function normalizeReason(value: FormDataEntryValue | null): ReportReason | null {
  const reason = String(value ?? "").trim();

  if (REPORT_REASONS.includes(reason as ReportReason)) {
    return reason as ReportReason;
  }

  return null;
}

function normalizeDescription(value: FormDataEntryValue | null) {
  return String(value ?? "").trim();
}

export async function reportBusinessReview(
  businessId: string,
  slug: string,
  reviewId: string,
  formData: FormData,
) {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect(
      `/auth/login?message=${encodeURIComponent(
        "Inicia sesión para reportar una reseña.",
      )}`,
    );
  }

  await requireCompleteProfile(
    supabase,
    user.id,
    "Completa tu perfil para reportar reseñas.",
  );

  const reason = normalizeReason(formData.get("reason"));
  const description = normalizeDescription(formData.get("description"));

  if (!reason) {
    redirect(
      buildReportRedirect(
        slug,
        "reviewError",
        "Selecciona un motivo válido para el reporte.",
      ),
    );
  }

  if (description.length < 10 || description.length > 1000) {
    redirect(
      buildReportRedirect(
        slug,
        "reviewError",
        "Describe el problema con al menos 10 caracteres y máximo 1000.",
      ),
    );
  }

  const { error } = await supabase.rpc("create_my_community_report", {
    p_target_type: "review",
    p_target_id: reviewId,
    p_parent_id: businessId,
    p_reason: reason,
    p_description: description,
  });

  if (error) {
    const message = error.code === "23505"
      ? "Ya tienes un reporte activo sobre esta reseña."
      : error.code === "22023"
        ? "Revisa los datos del reporte. No puedes reportar tu propia reseña."
        : error.code === "42501"
          ? "No tienes permiso para reportar o la reseña ya no está disponible."
          : "No pudimos registrar el reporte. Intenta de nuevo.";
    redirect(buildReportRedirect(slug, "reviewError", message));
  }

  revalidatePath(`/negocio/${slug}`);

  redirect(
    buildReportRedirect(
      slug,
      "reviewMessage",
      "Reporte enviado. Un administrador lo revisará.",
    ),
  );
}

function buildNewsReportRedirect(
  newsId: string,
  type: "commentMessage" | "commentError",
  message: string,
) {
  return `/noticias?${type}=${encodeURIComponent(message)}#noticia-${newsId}`;
}

export async function reportNewsComment(
  newsId: string,
  commentId: string,
  formData: FormData,
) {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect(
      `/auth/login?message=${encodeURIComponent(
        "Inicia sesión para reportar un comentario.",
      )}`,
    );
  }

  await requireCompleteProfile(
    supabase,
    user.id,
    "Completa tu perfil para reportar comentarios.",
  );

  const reason = normalizeReason(formData.get("reason"));
  const description = normalizeDescription(formData.get("description"));

  if (!reason) {
    redirect(
      buildNewsReportRedirect(
        newsId,
        "commentError",
        "Selecciona un motivo válido para el reporte.",
      ),
    );
  }

  if (description.length < 10 || description.length > 1000) {
    redirect(
      buildNewsReportRedirect(
        newsId,
        "commentError",
        "Describe el problema con al menos 10 caracteres y máximo 1000.",
      ),
    );
  }

  const { error } = await supabase.rpc("create_my_community_report", {
    p_target_type: "news_comment",
    p_target_id: commentId,
    p_parent_id: newsId,
    p_reason: reason,
    p_description: description,
  });

  if (error) {
    const message = error.code === "23505"
      ? "Ya tienes un reporte activo sobre este comentario."
      : error.code === "22023"
        ? "Revisa los datos del reporte. No puedes reportar tu propio comentario."
        : error.code === "42501"
          ? "No tienes permiso para reportar o el comentario ya no está disponible."
          : "No pudimos registrar el reporte. Intenta de nuevo.";
    redirect(buildNewsReportRedirect(newsId, "commentError", message));
  }

  revalidatePath("/noticias");

  redirect(
    buildNewsReportRedirect(
      newsId,
      "commentMessage",
      "Reporte enviado. Un administrador lo revisará.",
    ),
  );
}
