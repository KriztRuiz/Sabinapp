"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { requireCompleteProfile } from "@/lib/profiles/require-complete-profile";

function buildNewsCommentRedirect(
  newsId: string,
  type: "commentMessage" | "commentError",
  message: string,
) {
  return `/noticias?${type}=${encodeURIComponent(message)}#noticia-${newsId}`;
}

function normalizeComment(value: FormDataEntryValue | null) {
  return String(value ?? "").trim();
}

export async function submitNewsComment(newsId: string, formData: FormData) {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect(
      `/auth/login?message=${encodeURIComponent(
        "Inicia sesión para comentar noticias.",
      )}`,
    );
  }

  await requireCompleteProfile(
    supabase,
    user.id,
    "Completa tu perfil para comentar noticias.",
  );

  const comment = normalizeComment(formData.get("comment"));

  if (comment.length < 3 || comment.length > 1000) {
    redirect(
      buildNewsCommentRedirect(
        newsId,
        "commentError",
        "El comentario debe tener entre 3 y 1000 caracteres.",
      ),
    );
  }

  const { error } = await supabase.rpc("create_my_news_comment", {
    p_news_id: newsId,
    p_comment: comment,
  });

  if (error) {
    const message =
      error.code === "P0001" &&
      error.message.includes("Espera 30 segundos")
        ? "Espera 30 segundos antes de publicar otro comentario."
        : error.code === "22023"
          ? "Revisa tu comentario y evita compartir datos personales o enlaces."
          : error.code === "42501"
            ? "No tienes permiso para comentar o la noticia ya no está disponible."
            : "No pudimos guardar tu comentario. Intenta de nuevo.";

    redirect(
      buildNewsCommentRedirect(
        newsId,
        "commentError",
        message,
      ),
    );
  }

  revalidatePath("/noticias");

  redirect(
    buildNewsCommentRedirect(
      newsId,
      "commentMessage",
      "Tu comentario se publicó correctamente.",
    ),
  );
}
