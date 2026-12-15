import { ActivityHistory, activityLabel } from "@/components/activity-history";
import { requireModerationAccess } from "./moderation-access";
import { ModerationPage, type PageProps } from "./moderation-page";

type ModerationLog = {
  id: string;
  report_id: string;
  actor_name: string;
  target_type: string;
  action: string;
  previous_status: string;
  new_status: string;
  notes: string | null;
  created_at: string;
};

export default async function Page({ searchParams }: PageProps) {
  const { supabase, canManageReports } = await requireModerationAccess();
  const history = canManageReports
    ? await supabase.rpc("get_admin_community_moderation_logs", { p_limit: 50, p_offset: 0 })
    : null;
  const logs = (history?.data ?? []) as ModerationLog[];
  return (
    <ModerationPage reports={Boolean(canManageReports)} {...await searchParams}>
      {history && <ActivityHistory
        title="Historial de moderación comunitaria"
        description="Últimas 50 acciones sobre reportes de reseñas y comentarios."
        error={Boolean(history.error)}
        entries={logs.map((row) => ({
          id: row.id,
          heading: (row.target_type === "review" ? "Reseña" : "Comentario") + " · " + activityLabel(row.action),
          detail: row.actor_name + " · " + activityLabel(row.previous_status) + " → " + activityLabel(row.new_status) + " · Reporte " + row.report_id.slice(0, 8),
          note: row.notes,
          createdAt: row.created_at,
        }))}
      />}
    </ModerationPage>
  );
}
