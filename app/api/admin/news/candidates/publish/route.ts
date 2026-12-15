import { NextResponse } from "next/server";
import {
  PublishNewsCandidateError,
  publishNewsCandidate,
} from "@/lib/news-automation/publish-news-candidate";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

type PublishCandidateRequestBody = {
  candidateId?: unknown;
  classification?: unknown;
};

async function readRequestBody(request: Request): Promise<PublishCandidateRequestBody> {
  try {
    const body = (await request.json()) as unknown;

    if (typeof body === "object" && body !== null && !Array.isArray(body)) {
      return body as PublishCandidateRequestBody;
    }

    return {};
  } catch {
    return {};
  }
}

function readCandidateId(value: unknown) {
  return typeof value === "string" ? value.trim() : "";
}

async function requireAdminNewsPermission() {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    return {
      supabase,
      response: NextResponse.json(
        {
          ok: false,
          message: "Inicia sesión para publicar candidatos de noticias.",
        },
        { status: 401 },
      ),
    };
  }

  const { data: isAdmin, error: roleError } = await supabase.rpc("has_role", {
    role_key: "admin",
  });

  if (roleError || !isAdmin) {
    return {
      supabase,
      response: NextResponse.json(
        {
          ok: false,
          message: "No tienes permiso para publicar candidatos de noticias.",
        },
        { status: 403 },
      ),
    };
  }

  return {
    supabase,
    response: null,
  };
}

export async function GET() {
  return NextResponse.json(
    {
      ok: false,
      message:
        "Usa POST para publicar manualmente un candidato. Esta ruta requiere admin.",
    },
    { status: 405 },
  );
}

export async function POST(request: Request) {
  const { supabase, response } = await requireAdminNewsPermission();

  if (response) {
    return response;
  }

  const body = await readRequestBody(request);
  const candidateId = readCandidateId(body.candidateId);
  const classification = body.classification;
  if (classification !== "general" && classification !== "sensitive") {
    return NextResponse.json({ ok: false, message: "Selecciona una clasificación publicable." }, { status: 400 });
  }

  if (!candidateId) {
    return NextResponse.json(
      {
        ok: false,
        message: "Falta candidateId.",
      },
      { status: 400 },
    );
  }

  if (!/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(candidateId)) {
    return NextResponse.json(
      { ok: false, message: "Identificador de candidato invalido." },
      { status: 400 },
    );
  }

  try {
    const result = await publishNewsCandidate({
      supabase,
      candidateId,
      classification,
    });

    return NextResponse.json({
      ok: true,
      message: "Candidato publicado como noticia local.",
      ...result,
    });
  } catch (error) {
    return NextResponse.json(
      {
        ok: false,
        message:
          error instanceof PublishNewsCandidateError
            ? error.message
            : "No se pudo publicar el candidato de noticia. Inténtalo nuevamente.",
      },
      {
        status:
          error instanceof PublishNewsCandidateError
            ? error.statusCode
            : 500,
      },
    );
  }
}
