import { ActivityHistory, activityLabel } from "@/components/activity-history";
import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { updateProfileFromDashboard } from "./actions";
import { SaveProfileButton } from "./save-profile-button";
import ChangePasswordForm from "./change-password-form";

type PageProps = {
  searchParams: Promise<{
    message?: string;
  }>;
};

type ProfileRow = {
  email: string | null;
  username: string | null;
  phone: string | null;
  full_name: string | null;
  birthdate: string | null;
  sex: string | null;
  privacy_accepted_at: string | null;
  profile_completed_at: string | null;
  status: string;
};

function isProfileComplete(profile: ProfileRow | null) {
  return Boolean(
    profile?.full_name?.trim() &&
      profile.birthdate &&
      profile.privacy_accepted_at &&
      profile.profile_completed_at,
  );
}

function getSexLabel(value: string | null) {
  const labels: Record<string, string> = {
    female: "Femenino",
    male: "Masculino",
    prefer_not_to_say: "No decir",
  };

  return value ? labels[value] ?? value : "No decir";
}

export default async function DashboardProfilePage({ searchParams }: PageProps) {
  const params = await searchParams;
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/auth/login?message=Inicia sesión para continuar.");
  }

  const { data } = await supabase
    .from("profiles")
    .select(
      "email, username, phone, full_name, birthdate, sex, privacy_accepted_at, profile_completed_at, status",
    )
    .eq("id", user.id)
    .maybeSingle();

  const profile = data as ProfileRow | null;
  const profileComplete = isProfileComplete(profile);
  const { data: ageGroup } = await supabase.rpc("get_my_age_group");
    const { data: canPublish } = ageGroup === "minor" ? await supabase.rpc("can_publish_my_community_content") : { data: false };
  const reportsResult = profileComplete && profile?.status === "active"
    ? await supabase.rpc("get_my_community_reports")
    : null;
  const myReports = (reportsResult?.data ?? []) as { id: string; target_type: string; status: string; description: string | null; created_at: string }[];


  return (
    <main className="mx-auto max-w-3xl px-6 py-10">
      <Link
        href="/dashboard"
        className="inline-flex text-sm font-semibold text-orange-700 transition hover:text-orange-800"
      >
        ← Volver al panel
      </Link>

      <header className="mt-6 border-b border-gray-200 pb-6">
        <p className="text-sm font-medium text-orange-600">Sabinapp</p>

        <h1 className="mt-2 text-3xl font-bold text-gray-950">
          Tu perfil
        </h1>

        <p className="mt-3 max-w-2xl text-sm leading-6 text-gray-600">
          Completa tus datos básicos para participar en la comunidad, comentar
          noticias, publicar reseñas y registrar negocios.
        </p>
      </header>

      {ageGroup === "minor" && canPublish !== true && <p className="mt-6 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">La publicación de reseñas y comentarios está temporalmente deshabilitada para cuentas adolescentes mientras se implementa la autorización de su representante. Puedes consultar contenido público y enviar reportes de seguridad.</p>}

      {params.message ? (
        <div className="mt-6 rounded-2xl border border-amber-200 bg-amber-50 p-4 text-sm font-semibold text-amber-800">
          {params.message}
        </div>
      ) : null}

      <section className="mt-6 rounded-2xl border border-gray-200 bg-white p-6 shadow-sm">
        <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
          <div>
            <h2 className="text-xl font-bold text-gray-950">
              Estado del perfil
            </h2>

            <p className="mt-2 text-sm leading-6 text-gray-600">
              Estos datos no muestran tu correo ni tu teléfono públicamente.
            </p>
          </div>

          <span
            className={`w-fit rounded-full px-4 py-2 text-sm font-bold ${
              profileComplete
                ? "bg-green-100 text-green-800"
                : "bg-yellow-100 text-yellow-800"
            }`}
          >
            {profileComplete ? "Completo" : "Incompleto"}
          </span>
        </div>

        <dl className="mt-5 grid gap-4 text-sm sm:grid-cols-2">
          <div className="rounded-2xl bg-gray-50 p-4">
            <dt className="font-semibold text-gray-500">Correo</dt>
            <dd className="mt-1 text-gray-950">{profile?.email ?? user.email}</dd>
          </div>

          <div className="rounded-2xl bg-gray-50 p-4">
            <dt className="font-semibold text-gray-500">Nombre</dt>
            <dd className="mt-1 text-gray-950">
              {profile?.full_name || "Sin registrar"}
            </dd>
          </div>


          <div className="rounded-2xl bg-gray-50 p-4">
            <dt className="font-semibold text-gray-500">Usuario</dt>
            <dd className="mt-1 text-gray-950">
              {profile?.username || "Sin registrar"}
            </dd>
          </div>

          <div className="rounded-2xl bg-gray-50 p-4">
            <dt className="font-semibold text-gray-500">Telefono personal</dt>
            <dd className="mt-1 text-gray-950">
              {profile?.phone || "Sin registrar"}
            </dd>
          </div>
          <div className="rounded-2xl bg-gray-50 p-4">
            <dt className="font-semibold text-gray-500">Fecha de nacimiento</dt>
            <dd className="mt-1 text-gray-950">
              {profile?.birthdate || "Sin registrar"}
            </dd>
          </div>

          <div className="rounded-2xl bg-gray-50 p-4">
            <dt className="font-semibold text-gray-500">Sexo</dt>
            <dd className="mt-1 text-gray-950">{getSexLabel(profile?.sex ?? null)}</dd>
          </div>
        </dl>
      </section>

      <section className="mt-6 rounded-2xl border border-gray-200 bg-white p-6 shadow-sm">
        <h2 className="text-xl font-bold text-gray-950">
          Completar datos
        </h2>

        <p className="mt-2 text-sm leading-6 text-gray-600">
          Usa datos reales. Sabinapp los usa para reducir cuentas falsas,
          moderar abusos y proteger a la comunidad.
        </p>

        <form action={updateProfileFromDashboard} className="mt-6 space-y-4">

          <div>
            <label
              htmlFor="username"
              className="block text-sm font-medium text-gray-800"
            >
              Nombre de usuario (opcional)
            </label>

            <input
              id="username"
              name="username"
              type="text"
              minLength={3}
              maxLength={30}
              pattern="[A-Za-z][A-Za-z0-9_]{2,29}"
              autoComplete="username"
              autoCapitalize="none"
              spellCheck={false}
              defaultValue={profile?.username ?? ""}
              placeholder="ejemplo_usuario"
              className="mt-2 w-full rounded-lg border border-gray-300 px-3 py-2 text-gray-950 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-100"
            />

            <p className="mt-2 text-xs text-gray-500">
              Entre 3 y 30 caracteres. Letras, numeros y guion bajo.
              Se guardara en minusculas y debe ser unico.
              Tu nombre de usuario es público y aparecerá en tus comentarios y reseñas.
              Evita usar tu nombre real, teléfono, fecha de nacimiento u otros datos personales.
              Si lo dejas vacío, aparecerás como Usuario local.
            </p>
          </div>

          <div>
            <label
              htmlFor="phone"
              className="block text-sm font-medium text-gray-800"
            >
              Telefono personal (opcional)
            </label>

            <input
              id="phone"
              name="phone"
              type="tel"
              inputMode="tel"
              maxLength={16}
              pattern="[+]?[0-9]{10,15}"
              autoComplete="tel"
              defaultValue={profile?.phone ?? ""}
              placeholder="8241234567"
              className="mt-2 w-full rounded-lg border border-gray-300 px-3 py-2 text-gray-950 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-100"
            />

            <p className="mt-2 text-xs text-gray-500">
              Usa entre 10 y 15 digitos, con + opcional al inicio.
              Este telefono no se mostrara automaticamente en paginas publicas.
            </p>
          </div>
          <div>
            <label
              htmlFor="full_name"
              className="block text-sm font-medium text-gray-800"
            >
              Nombre completo
            </label>
            <input
              id="full_name"
              name="full_name"
              type="text"
              required
              minLength={3}
              maxLength={120}
              autoComplete="name"
              defaultValue={profile?.full_name ?? ""}
              className="mt-2 w-full rounded-lg border border-gray-300 px-3 py-2 text-gray-950 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-100"
              placeholder="Nombre y apellido"
            />
          </div>

          <div>
            <label
              htmlFor="birthdate"
              className="block text-sm font-medium text-gray-800"
            >
              Fecha de nacimiento
            </label>
            <input
              id="birthdate"
              name="birthdate"
              type="date"
              required
              autoComplete="bday"
              readOnly={Boolean(profile?.birthdate)}
              defaultValue={profile?.birthdate ?? ""}
              className="mt-2 w-full rounded-lg border border-gray-300 px-3 py-2 text-gray-950 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-100 read-only:bg-gray-100"
            />
            {profile?.birthdate && (
              <p className="mt-1 text-sm text-gray-600">
                Para corregir tu fecha de nacimiento, solicita ayuda a Administración.
              </p>
            )}
          </div>

          <div>
            <label
              htmlFor="sex"
              className="block text-sm font-medium text-gray-800"
            >
              Sexo (opcional)
            </label>
            <select
              id="sex"
              name="sex"
              defaultValue={profile?.sex === "prefer_not_to_say" ? "" : profile?.sex ?? ""}
              className="mt-2 w-full rounded-lg border border-gray-300 px-3 py-2 text-gray-950 outline-none focus:border-orange-500 focus:ring-2 focus:ring-orange-100"
            >
              <option value="">No decir</option>
              <option value="female">Femenino</option>
              <option value="male">Masculino</option>
            </select>
          </div>

          <label className="flex gap-3 rounded-lg border border-gray-200 bg-gray-50 p-3 text-sm text-gray-700">
            <input
              name="privacy_accepted"
              type="checkbox"
              required
              defaultChecked={Boolean(profile?.privacy_accepted_at)}
              className="mt-1 size-4 shrink-0"
            />
            <span>
              Confirmo que los datos proporcionados son reales y acepto que
              Sabinapp los use para proteger la comunidad y moderar cuentas
              falsas o abusivas.
            </span>
          </label>

          <SaveProfileButton />
        </form>
      </section>

      <section className="mt-6 rounded-2xl border border-gray-200 bg-white p-6 shadow-sm">
        <h2 className="text-xl font-bold text-gray-950">
          Seguridad de la cuenta
        </h2>
        <p className="mt-2 text-sm leading-6 text-gray-600">
          Cambia tu contraseña para mantener protegida tu cuenta.
          Necesitarás conocer tu contraseña actual.
        </p>
        <ChangePasswordForm />
        {user.email && !user.email_confirmed_at && (
          <div className="mt-6 border-t border-gray-200 pt-4">
            <p className="text-sm text-gray-600">Tu correo está pendiente de confirmación.</p>
            <Link
              href="/auth/sign-up-success"
              className="mt-2 inline-flex text-sm font-semibold text-orange-700 hover:text-orange-800"
            >
              Reenviar correo de confirmación
            </Link>
          </div>
        )}
      </section>

      <section className="mt-6 rounded-2xl border bg-white p-6"><h2 className="text-xl font-bold">Vinculación con representante legal</h2><Link href="/dashboard/perfil/vinculacion" className="mt-3 inline-flex font-semibold text-orange-700 underline">Consultar vinculaciones</Link></section>

      <section className="mt-6 rounded-2xl border bg-white p-6"><h2 className="text-xl font-bold">Documentos legales y privacidad</h2><Link href="/dashboard/perfil/legal" className="mt-3 inline-flex font-semibold text-orange-700 underline">Consultar mis registros legales</Link></section>

      <section className="mt-6 rounded-2xl border bg-white p-6"><h2 className="text-xl font-bold">Estadísticas personales</h2><Link href="/dashboard/perfil/estadisticas" className="mt-3 inline-flex font-semibold text-orange-700 underline">Consultar mis preferencias</Link></section>

      {reportsResult && <ActivityHistory
        title="Mis reportes comunitarios"
        description="Consulta el estado de tus reportes. Los datos de otros usuarios y las notas administrativas son privados."
        error={Boolean(reportsResult.error)}
        entries={myReports.slice(0, 50).map((report) => ({
          id: report.id,
          heading: (report.target_type === "review" ? "Reseña" : report.target_type === "news_comment" ? "Comentario" : "Reporte") + " · " + activityLabel(report.status),
          note: report.description,
          createdAt: report.created_at,
        }))}
      />}
    </main>
  );
}
