type HistoryEntry = {
  id: string;
  heading: string;
  detail?: string | null;
  note?: string | null;
  createdAt: string;
};

export function ActivityHistory({ title, entries, error, description }: {
  title: string;
  entries: HistoryEntry[];
  error?: boolean;
  description?: string;
}) {
  return (
    <section className="mt-6 rounded-2xl border border-gray-200 bg-white p-6 shadow-sm">
      <h2 className="text-xl font-bold text-gray-950">{title}</h2>
      {description && <p className="mt-2 text-sm text-gray-600">{description}</p>}
      {error ? (
        <p role="alert" className="mt-4 text-sm text-red-800">No pudimos consultar este historial.</p>
      ) : entries.length === 0 ? (
        <p className="mt-4 text-sm text-gray-600">No hay registros disponibles.</p>
      ) : (
        <ul className="mt-4 divide-y divide-gray-200">
          {entries.map((entry) => (
            <li key={entry.id} className="py-4">
              <p className="font-semibold text-gray-950">{entry.heading}</p>
              <time dateTime={entry.createdAt} className="text-xs text-gray-600">
                {new Intl.DateTimeFormat("es-MX", { dateStyle: "medium", timeStyle: "short", timeZone: "America/Monterrey" }).format(new Date(entry.createdAt))}
              </time>
              {entry.detail && <p className="mt-1 text-sm text-gray-700">{entry.detail}</p>}
              {entry.note && <p className="mt-1 whitespace-pre-wrap break-words text-sm text-gray-700">{entry.note}</p>}
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

export function activityLabel(action: string) {
  const labels: Record<string, string> = {
    mark_in_review: "En revisión", resolve: "Resuelto", reject: "Rechazado",
    close: "Cerrado", hide_content: "Contenido ocultado", status_changed: "Cambio de estado",
    approve: "Aprobado", approved: "Aprobado", rejected: "Rechazado",
    hide: "Ocultado", hidden: "Ocultado", publish: "Publicado", published: "Publicado",
    extend: "Vigencia ampliada", extended: "Vigencia ampliada", restore: "Restaurado", restored: "Restaurado",
    archive: "Archivado", archived: "Archivado", send_to_review: "Enviado a revisión", sent_to_review: "Enviado a revisión",
    suspend: "Suspendido", suspended: "Suspendido", unsuspend: "Reactivado", unsuspended: "Reactivado",
    new: "Nuevo", in_review: "En revisión", resolved: "Resuelto", closed: "Cerrado",
  };
  return labels[action] ?? action;
}
