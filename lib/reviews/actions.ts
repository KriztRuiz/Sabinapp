"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { requireCompleteProfile } from "@/lib/profiles/require-complete-profile";

function buildReviewRedirect(
  slug: string,
  type: "reviewMessage" | "reviewError",
  message: string,
) {
  return `/negocio/${slug}?${type}=${encodeURIComponent(message)}#opiniones`;
}

function normalizeComment(value: FormDataEntryValue | null) {
  const comment = String(value ?? "").trim();

  return comment.length > 0 ? comment : null;
}

function normalizeRating(value: FormDataEntryValue | null) {
  const rawRating = String(value ?? "").trim();

  if (!rawRating) {
    return null;
  }

  const rating = Number(rawRating);

  if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
    return undefined;
  }

  return rating;
}

function normalizeId(value: FormDataEntryValue | null) {
  const id = String(value ?? "").trim();

  return id.length > 0 ? id : null;
}

export async function submitBusinessReview(
  businessId: string,
  slug: string,
  formData: FormData,
) {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect(
      `/auth/login?message=${encodeURIComponent(
        "Inicia sesión para comentar o calificar.",
      )}`,
    );
  }

  await requireCompleteProfile(
    supabase,
    user.id,
    "Completa tu perfil para publicar reseñas.",
  );

  const reviewId = normalizeId(formData.get("reviewId"));
  const rating = normalizeRating(formData.get("rating"));
  const comment = normalizeComment(formData.get("comment"));

  if (rating === undefined) {
    redirect(
      buildReviewRedirect(
        slug,
        "reviewError",
        "Selecciona una calificación válida.",
      ),
    );
  }

  if (rating === null && !comment) {
    redirect(
      buildReviewRedirect(
        slug,
        "reviewError",
        "Agrega una calificación, un comentario o ambas cosas.",
      ),
    );
  }

  if (comment && (comment.length < 3 || comment.length > 1000)) {
    redirect(
      buildReviewRedirect(
        slug,
        "reviewError",
        "El comentario debe tener entre 3 y 1000 caracteres.",
      ),
    );
  }

  const { error } = await supabase.rpc("save_my_business_review", {
    p_business_id: businessId,
    p_business_slug: slug,
    p_review_id: reviewId,
    p_rating: rating,
    p_comment: comment,
  });

  if (error) {
    const wait = error.code === "P0001" ? /^Debes esperar (\d+) minutos/.exec(error.message) : null;
    const message = wait
      ? `Debes esperar ${wait[1]} minutos antes de publicar o modificar otra reseña.`
      : error.code === "22023"
        ? "Revisa el contenido de tu reseña y evita compartir datos personales o enlaces."
        : error.code === "42501"
          ? "No tienes permiso para realizar esta operación o la reseña ya no está disponible."
          : "No pudimos guardar tu reseña. Intenta de nuevo.";
    redirect(buildReviewRedirect(slug, "reviewError", message));
  }

  revalidatePath(`/negocio/${slug}`);
  redirect(
    buildReviewRedirect(
      slug,
      "reviewMessage",
      reviewId ? "Tu reseña se modificó correctamente." : "Tu reseña se guardó correctamente.",
    ),
  );
}
