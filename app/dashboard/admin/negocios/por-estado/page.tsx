import { ActivityHistory, activityLabel } from "@/components/activity-history";
import { requireModerationAccess } from "../moderation-access";
import { ModerationPage, type PageProps } from "../moderation-page";
import Link from "next/link";
import { ConfirmAdminActionButton } from "../confirm-admin-action-button";
import {
  approveBusinessForReview,
  archiveBusinessFromAdmin,
  extendBusinessExpiration,
  hideBusinessFromPublic,
  publishApprovedBusiness,
  rejectBusinessForReview,
  restoreHiddenBusinessToPublic,
  suspendBusinessFromAdmin,
  unsuspendBusinessFromAdmin,
} from "../actions";
import { formatDate } from "../moderation-format";

type NamedRelation =
  | {
      name: string;
    }
  | {
      name: string;
    }[]
  | null;

type BusinessStatus =
  | "draft"
  | "pending_review"
  | "approved"
  | "rejected"
  | "published"
  | "hidden"
  | "suspended"
  | "archived"
  | "expired";

type BusinessReviewRow = {
  id: string;
  name: string;
  slug: string;
  status: BusinessStatus;
  is_published: boolean;
  is_adult_content: boolean;
  show_in_search: boolean;
  show_in_home: boolean;
  short_description: string;
  business_type: NamedRelation;
  category: NamedRelation;
  submitted_at: string | null;
  approved_at: string | null;
  rejected_at: string | null;
  rejection_reason: string | null;
  suspended_at: string | null;
  suspension_reason: string | null;
  published_at: string | null;
  hidden_at: string | null;
  archived_at: string | null;
  starts_at: string | null;
  ends_at: string | null;
  expires_at: string | null;
  created_at: string;
  updated_at: string;
};

const STATUS_LABELS: Record<BusinessStatus, string> = {
  draft: "Borrador",
  pending_review: "Pendiente de revisión",
  approved: "Aprobado",
  rejected: "Rechazado",
  published: "Publicado",
  hidden: "Retirado del público",
  suspended: "Suspendido",
  archived: "Archivado",
  expired: "Expirado",
};

const STATUS_BADGE_CLASSES: Record<BusinessStatus, string> = {
  draft: "bg-gray-100 text-gray-700",
  pending_review: "bg-yellow-100 text-yellow-800",
  approved: "bg-blue-100 text-blue-800",
  rejected: "bg-red-100 text-red-800",
  published: "bg-green-100 text-green-800",
  hidden: "bg-slate-100 text-slate-800",
  suspended: "bg-orange-100 text-orange-800",
  archived: "bg-zinc-100 text-zinc-800",
  expired: "bg-purple-100 text-purple-800",
};

function getRelationName(relation: NamedRelation) {
  if (!relation) {
    return null;
  }

  if (Array.isArray(relation)) {
    return relation[0]?.name ?? null;
  }

  return relation.name;
}

function getPublicVisibilityStatus(business: BusinessReviewRow) {
  const isExpired = business.expires_at
    ? new Date(business.expires_at).getTime() < Date.now()
    : false;

  if (business.status === "pending_review") {
    return {
      label: "En revisión",
      detail: "Pendiente de revisión administrativa.",
      canOpenPublicPage: false,
      badgeClass: "bg-yellow-100 text-yellow-800",
    };
  }

  if (business.status === "approved" && !business.is_published) {
    return {
      label: "Aprobado, falta publicar",
      detail: "Ya está aprobado, pero falta publicarlo.",
      canOpenPublicPage: false,
      badgeClass: "bg-blue-100 text-blue-800",
    };
  }

  if (business.status === "rejected") {
    return {
      label: "Rechazado",
      detail: "No aparece públicamente porque fue rechazado.",
      canOpenPublicPage: false,
      badgeClass: "bg-red-100 text-red-800",
    };
  }

  if (business.status === "hidden" || business.hidden_at) {
    return {
      label: "Oculto",
      detail: "No aparece públicamente porque fue ocultado.",
      canOpenPublicPage: false,
      badgeClass: "bg-gray-200 text-gray-800",
    };
  }

  if (business.status === "suspended") {
    return {
      label: "Suspendido",
      detail: "No aparece públicamente porque está suspendido.",
      canOpenPublicPage: false,
      badgeClass: "bg-orange-100 text-orange-800",
    };
  }

  if (business.status === "archived") {
    return {
      label: "Archivado",
      detail: "No aparece públicamente porque está archivado.",
      canOpenPublicPage: false,
      badgeClass: "bg-zinc-100 text-zinc-800",
    };
  }

  if (business.status === "expired" || isExpired) {
    return {
      label: "Vencido",
      detail: "No aparece públicamente porque su vigencia expiró.",
      canOpenPublicPage: false,
      badgeClass: "bg-purple-100 text-purple-800",
    };
  }

  if (!business.is_published || business.status !== "published") {
    return {
      label: "No publicado",
      detail: "No aparece públicamente porque todavía no está publicado.",
      canOpenPublicPage: false,
      badgeClass: "bg-gray-100 text-gray-700",
    };
  }

  if (business.is_adult_content) {
    return {
      label: "Contenido adulto",
      detail: "No aparece en el directorio público general por contenido adulto.",
      canOpenPublicPage: false,
      badgeClass: "bg-red-100 text-red-800",
    };
  }

  if (!business.show_in_search) {
    return {
      label: "Fuera de búsqueda",
      detail: "Está publicado, pero no aparece en el directorio público.",
      canOpenPublicPage: false,
      badgeClass: "bg-slate-100 text-slate-800",
    };
  }

  if (!business.show_in_home) {
    return {
      label: "Visible sin portada",
      detail: "Aparece en el directorio, pero no se destacará en portada.",
      canOpenPublicPage: true,
      badgeClass: "bg-green-100 text-green-800",
    };
  }

  return {
    label: "Visible públicamente",
    detail: "Aparece en el directorio público.",
    canOpenPublicPage: true,
    badgeClass: "bg-green-100 text-green-800",
  };
}

function canOpenPublicPage(business: BusinessReviewRow) {
  const isExpired = business.expires_at
    ? new Date(business.expires_at).getTime() < Date.now()
    : false;

  return (
    business.status === "published" &&
    business.is_published === true &&
    business.is_adult_content === false &&
    business.show_in_search === true &&
    !isExpired
  );
}

function isBusinessExpired(business: BusinessReviewRow) {
  return business.expires_at
    ? new Date(business.expires_at).getTime() < Date.now()
    : false;
}

function getAdminGroupStatus(business: BusinessReviewRow): BusinessStatus {
  const isExpired = business.expires_at
    ? new Date(business.expires_at).getTime() < Date.now()
    : false;

  if (business.status === "published" && isExpired) {
    return "expired";
  }

  return business.status;
}

function groupByStatus(businesses: BusinessReviewRow[]) {
  return businesses.reduce<Record<BusinessStatus, BusinessReviewRow[]>>(
    (groups, business) => {
      groups[getAdminGroupStatus(business)].push(business);
      return groups;
    },
    {
      draft: [],
      pending_review: [],
      approved: [],
      rejected: [],
      published: [],
      hidden: [],
      suspended: [],
      archived: [],
      expired: [],
    },
  );
}

export default async function Page({ searchParams }: PageProps) {
  const { supabase, canManageReports } = await requireModerationAccess();
  const { data, error } = await supabase
    .rpc("get_admin_businesses")
    .select(
      `
      id,
      name,
      slug,
      status,
      is_published,
      is_adult_content,
      show_in_search,
      show_in_home,
      short_description,
      business_type:business_types (
        name
      ),
      category:categories (
        name
      ),
      submitted_at,
      approved_at,
      rejected_at,
      rejection_reason,
      suspended_at,
      suspension_reason,
      published_at,
      hidden_at,
      archived_at,
      starts_at,
      ends_at,
      expires_at,
      created_at,
      updated_at
    `,
    )
    .order("updated_at", { ascending: false });

  const businesses = (data ?? []) as unknown as BusinessReviewRow[];
  const grouped = groupByStatus(businesses);

  const reviewQueue: BusinessStatus[] = [
    "pending_review",
    "approved",
    "published",
    "hidden",
    "rejected",
    "expired",
    "archived",
    "suspended",
    "draft",
  ];

  const history = await supabase.rpc("get_admin_business_review_logs", { p_limit: 50, p_offset: 0 });
  const historyRows = (history.data ?? []) as { id: string; action: string; business_name: string; actor_name: string; notes: string | null; created_at: string }[];

  return (
    <ModerationPage section="por-estado" reports={Boolean(canManageReports)} {...await searchParams}>
      {error && <p role="alert">No se pudieron cargar los negocios. Vuelve a intentarlo.</p>}
              {!error ? (
                <section className="mt-8 rounded-3xl border border-gray-200 bg-white p-6 shadow-sm">
                  <div>
                    <p className="text-sm font-black uppercase tracking-[0.22em] text-gray-500">
                      Resumen de negocios
                    </p>

                    <h2 className="mt-2 text-2xl font-black text-gray-950">
                      Negocios existentes por estado
                    </h2>

                    <p className="mt-2 max-w-3xl text-sm leading-6 text-gray-600">
                      Este resumen muestra el total de negocios registrados y cómo se
                      distribuyen según su estado actual.
                    </p>
                  </div>

                  <div className="mt-5 grid gap-4 md:grid-cols-3 lg:grid-cols-5">
                    <article className="rounded-3xl border border-gray-200 bg-gray-50 p-5">
                      <p className="text-sm font-bold text-gray-500">
                        Total de negocios existentes
                      </p>

                      <p className="mt-2 text-3xl font-black">
                        {businesses.length}
                      </p>
                    </article>

                    {reviewQueue.map((status) => (
                      <article
                        key={status}
                        className="rounded-3xl border border-gray-200 bg-white p-5"
                      >
                        <p className="text-sm font-bold text-gray-500">
                          {STATUS_LABELS[status]}
                        </p>

                        <p className="mt-2 text-3xl font-black">
                          {grouped[status].length}
                        </p>
                      </article>
                    ))}
                  </div>
                </section>
              ) : null}

              {!error ? (
                <section id="negocios-por-estado" className="mt-8 rounded-3xl border border-gray-200 bg-white p-6 shadow-sm">
                  <div>
                    <p className="text-sm font-black uppercase tracking-[0.22em] text-gray-500">
      Detalle de negocios
                    </p>

                    <h2 className="mt-2 text-2xl font-black text-gray-950">
      Detalle de negocios por estado
                    </h2>

                    <p className="mt-2 max-w-3xl text-sm leading-6 text-gray-600">
                      Abre sólo el grupo que necesites revisar. Esta sección muestra
                      los registros completos y sus acciones de moderación.
                    </p>
                  </div>

                  <div className="mt-5 space-y-4">
                    {reviewQueue.map((status) => {
                    const items = grouped[status];

                    if (items.length === 0) {
                      return null;
                    }

                    return (
                      <details
                        key={status}
                        className="rounded-3xl border border-gray-200 bg-gray-50 p-5"
                        open={status === "pending_review" || status === "approved"}
                      >
                        <summary className="cursor-pointer list-none">
                          <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                            <div>
                              <h2 className="text-2xl font-black text-gray-950">
                                {STATUS_LABELS[status]}
                              </h2>

                              <p className="mt-1 text-sm font-semibold text-gray-500">
                                {items.length} negocio
                                {items.length === 1 ? "" : "s"} en este estado
                              </p>
                            </div>

                            <span className="w-fit rounded-full bg-gray-100 px-4 py-2 text-sm font-black text-gray-800">
                              Abrir / cerrar
                            </span>
                          </div>
                        </summary>

                        <div className="mt-4 grid gap-4">
                          {items.map((business) => (
                            <article
                              key={business.id}
                              className="rounded-3xl border border-gray-200 bg-white p-6 shadow-sm"
                            >
                              <div className="flex flex-col gap-4 lg:flex-row lg:items-start lg:justify-between">
                                <div>
                                  <div className="flex flex-wrap items-center gap-2">
                                    <span
                                      className={`rounded-full px-3 py-1 text-xs font-black ${STATUS_BADGE_CLASSES[business.status]}`}
                                    >
                                      {STATUS_LABELS[business.status]}
                                    </span>

                                    {(() => {
                                      const publicVisibility =
                                        getPublicVisibilityStatus(business);

                                      return (
                                        <span
                                          className={`rounded-full px-3 py-1 text-xs font-black ${publicVisibility.badgeClass}`}
                                        >
                                          {publicVisibility.label}
                                        </span>
                                      );
                                    })()}
                                  </div>

                                  <h3 className="mt-4 text-2xl font-black">
                                    {business.name}
                                  </h3>

                                  <p className="mt-1 text-sm font-semibold text-gray-500">
                                    /negocio/{business.slug}
                                  </p>

                                  <p className="mt-3 max-w-3xl leading-7 text-gray-600">
                                    {business.short_description}
                                  </p>

                                  <div className="mt-3 flex flex-wrap gap-2">
                                    <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-800">
                                      Tipo: {getRelationName(business.business_type) ?? "Sin tipo"}
                                    </span>

                                    <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-800">
                                      Categoría: {getRelationName(business.category) ?? "Sin categoría"}
                                    </span>
                                  </div>

                                  {business.rejection_reason ? (
                                    <p className="mt-4 rounded-2xl bg-red-50 p-4 text-sm font-semibold text-red-800">
                                      {business.status === "rejected" ? "Motivo de rechazo" : "Motivo del rechazo anterior"}: {business.rejection_reason}
                                    </p>
                                  ) : null}

                                  {business.suspension_reason ? (
                                    <p className="mt-4 rounded-2xl bg-orange-50 p-4 text-sm font-semibold text-orange-800">
                                      Motivo de suspensión:{" "}
                                      {business.suspension_reason}
                                    </p>
                                  ) : null}

                                  <p className="mt-4 rounded-2xl bg-slate-50 p-4 text-sm font-semibold text-slate-800">
                                    Visibilidad:{" "}
                                    {getPublicVisibilityStatus(business).detail}
                                  </p>
                                </div>

                                <div className="flex shrink-0 flex-col gap-2 text-sm text-gray-600 lg:min-w-72">
                                  <p>
                                    <strong>Creado:</strong>{" "}
                                    {formatDate(business.created_at)}
                                  </p>

                                  <p>
                                    <strong>Actualizado:</strong>{" "}
                                    {formatDate(business.updated_at)}
                                  </p>

                                  <p>
                                    <strong>Envío registrado:</strong>{" "}
                                    {formatDate(business.submitted_at)}
                                    {business.status === "pending_review" && business.submitted_at && (
                                      <span className="block text-sm text-gray-600">Los reenvíos del titular conservan la fecha de envío registrada.</span>
                                    )}
                                  </p>

                                  <p>
                                    <strong>Aprobado:</strong>{" "}
                                    {formatDate(business.approved_at)}
                                  </p>

                                  <p>
                                    <strong>Publicado:</strong>{" "}
                                    {formatDate(business.published_at)}
                                  </p>

                                  <p>
                                    <strong>Vence:</strong>{" "}
                                    {formatDate(business.expires_at)}
                                  </p>

                                  <div className="mt-4 flex flex-wrap gap-2">
                                    {getPublicVisibilityStatus(business)
                                      .canOpenPublicPage ? (
                                      <Link
                                        href={`/negocio/${business.slug}`}
                                        className="rounded-full bg-gray-950 px-4 py-2 text-sm font-bold text-white transition hover:bg-gray-800"
                                      >
                                        Ver pública
                                      </Link>
                                    ) : null}

                                    {business.status !== "archived" ? (


                                      <Link


                                        href={`/dashboard/negocios/${business.id}/edit`}


                                        className="rounded-full border border-gray-300 px-4 py-2 text-sm font-bold text-gray-800 transition hover:bg-gray-50"


                                      >


                                        Editar


                                      </Link>


                                    ) : (


                                      <span className="rounded-full border border-gray-200 bg-gray-50 px-4 py-2 text-sm font-bold text-gray-500">


                                        Archivado sin edición


                                      </span>


                                    )}

                                      {!canOpenPublicPage(business) ? (
                                        <Link
                                          href={`/dashboard/admin/negocios/${business.id}/preview`}
                                          target="_blank"
                                          rel="noreferrer"
                                          className="rounded-full border border-gray-300 px-4 py-2 text-sm font-bold text-gray-800 transition hover:bg-gray-50"
                                        >
                                          Vista previa
                                        </Link>
                                      ) : null}
                                  </div>

                                  <div id="admin-actions" className="mt-5 space-y-3">

                                    {business.status === "pending_review" ? (
                                      <form action={approveBusinessForReview}>
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres aprobar la revisión de este negocio? Quedará aprobado, pero todavía no será publicado."
                                          className="w-full rounded-full bg-blue-600 px-4 py-2 text-sm font-black text-white transition hover:bg-blue-700"
                                        >
                                          Aprobar revisión
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {business.status === "approved" ? (
                                      <form action={publishApprovedBusiness}>
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres publicar este negocio? Aparecerá públicamente en Sabinapp."
                                          className="w-full rounded-full bg-green-600 px-4 py-2 text-sm font-black text-white transition hover:bg-green-700"
                                        >
                                          Publicar negocio
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {business.status === "pending_review" ||
                                    business.status === "approved" ? (
                                      <form
                                        action={rejectBusinessForReview}
                                        className="rounded-2xl border border-red-100 bg-red-50 p-3"
                                      >
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <label
                                          htmlFor={`rejection-${business.id}`}
                                          className="text-xs font-black uppercase tracking-[0.18em] text-red-700"
                                        >
                                          Motivo de rechazo
                                        </label>

                                        <textarea
                                          id={`rejection-${business.id}`}
                                          name="rejectionReason"
                                          required
                                          minLength={10}
                                          maxLength={1000}
                                          rows={3}
                                          placeholder="Ejemplo: falta información verificable del negocio."
                                          className="mt-2 w-full rounded-xl border border-red-200 bg-white p-3 text-sm text-gray-950 outline-none focus:border-red-400 focus:ring-2 focus:ring-red-100"
                                        />

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres rechazar este negocio? Se guardará el motivo de rechazo y dejará de estar publicado."
                                          className="mt-3 w-full rounded-full bg-red-600 px-4 py-2 text-sm font-black text-white transition hover:bg-red-700"
                                        >
                                          Rechazar
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {business.status === "hidden" ? (
                                      <form action={restoreHiddenBusinessToPublic}>
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres volver a mostrar este negocio? Aparecerá públicamente si no está vencido."
                                          className="w-full rounded-full bg-green-600 px-4 py-2 text-sm font-black text-white transition hover:bg-green-700"
                                        >
                                          Volver a mostrar
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {["approved", "published", "hidden", "suspended"].includes(business.status) ? (
                                      <form
                                        action={business.status === "suspended" ? unsuspendBusinessFromAdmin : suspendBusinessFromAdmin}
                                        className="rounded-2xl border border-orange-200 bg-orange-50 p-3"
                                      >
                                        <input type="hidden" name="businessId" value={business.id} />
                                        <label
                                          htmlFor={`suspension-${business.id}`}
                                          className="text-xs font-black uppercase tracking-[0.18em] text-orange-800"
                                        >
                                          {business.status === "suspended" ? "Motivo para levantar la suspensión" : "Motivo de suspensión"}
                                        </label>
                                        {business.status === "suspended" ? (
                                          <p className="mt-2 text-sm text-orange-900">El negocio volverá a revisión y no se publicará automáticamente.</p>
                                        ) : (
                                          <p className="mt-2 text-sm text-orange-900">El negocio quedará fuera del directorio público.</p>
                                        )}
                                        <textarea
                                          id={`suspension-${business.id}`}
                                          name="suspensionReason"
                                          required
                                          minLength={10}
                                          maxLength={1000}
                                          rows={3}
                                          className="mt-2 w-full rounded-xl border border-orange-200 bg-white p-3 text-sm text-gray-950 outline-none focus:border-orange-400 focus:ring-2 focus:ring-orange-100"
                                        />
                                        <ConfirmAdminActionButton
                                          confirmMessage={business.status === "suspended" ? "¿Levantar la suspensión y devolver el negocio a revisión?" : "¿Suspender este negocio y retirarlo del público?"}
                                          className="mt-3 w-full rounded-full bg-orange-700 px-4 py-2 text-sm font-black text-white transition hover:bg-orange-800"
                                        >
                                          {business.status === "suspended" ? "Levantar suspensión" : "Suspender negocio"}
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {business.status === "hidden" ||
                                    business.status === "rejected" ||
                                    business.status === "expired" ||
                                    (business.status === "published" &&
                                      isBusinessExpired(business)) ? (
                                      <form action={archiveBusinessFromAdmin}>
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres archivar este negocio? No se borrará físicamente, pero saldrá del flujo normal."
                                          className="w-full rounded-full bg-red-700 px-4 py-2 text-sm font-black text-white transition hover:bg-red-800"
                                        >
                                          Archivar negocio
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {business.expires_at ? (
                                      <form
                                        action={extendBusinessExpiration}
                                        className="rounded-2xl border border-purple-100 bg-purple-50 p-3"
                                      >
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <label
                                          htmlFor={`days-${business.id}`}
                                          className="text-xs font-black uppercase tracking-[0.18em] text-purple-700"
                                        >
                                          Actualizar vigencia
                                        </label>

                                        <select
                                          id={`days-${business.id}`}
                                          name="days"
                                          defaultValue="30"
                                          className="mt-2 w-full rounded-xl border border-purple-200 bg-white p-3 text-sm text-gray-950 outline-none focus:border-purple-400 focus:ring-2 focus:ring-purple-100"
                                        >
                                          <option value="30">Extender 30 días</option>
                                          <option value="90">Extender 90 días</option>
                                          <option value="180">Extender 180 días</option>
                                          <option value="365">Extender 365 días</option>
                                        </select>

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres extender la vigencia de este negocio?"
                                          className="mt-3 w-full rounded-full bg-purple-600 px-4 py-2 text-sm font-black text-white transition hover:bg-purple-700"
                                        >
                                          Extender vigencia
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}

                                    {business.status === "published" &&
                                    !isBusinessExpired(business) ? (
                                      <form action={hideBusinessFromPublic}>
                                        <input
                                          type="hidden"
                                          name="businessId"
                                          value={business.id}
                                        />

                                        <ConfirmAdminActionButton
                                          confirmMessage="¿Seguro que quieres ocultar este negocio? Dejará de aparecer públicamente en Sabinapp."
                                          className="w-full rounded-full bg-gray-700 px-4 py-2 text-sm font-black text-white transition hover:bg-gray-800"
                                        >
                                          Ocultar
                                        </ConfirmAdminActionButton>
                                      </form>
                                    ) : null}
                                  </div>
                                </div>
                              </div>
                            </article>
                          ))}
                        </div>
                      </details>
                    );
                    })}
                  </div>
                </section>
              ) : null}
      <ActivityHistory
        title="Historial administrativo de negocios"
        description="Últimas 50 acciones de moderación."
        error={Boolean(history.error)}
        entries={historyRows.map((row) => ({ id: row.id, heading: activityLabel(row.action) + " · " + row.business_name, detail: row.actor_name, note: row.notes, createdAt: row.created_at }))}
      />
    </ModerationPage>
  );
}
