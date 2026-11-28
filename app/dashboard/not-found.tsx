import { NotFoundView } from "@/components/not-found-view";

export const metadata = { title: "Esta página del panel no está disponible | Sabinapp" };

export default function NotFound() {
  return (
    <NotFoundView
      title="Esta página del panel no está disponible"
      description="Vuelve al panel para consultar las opciones disponibles en tu cuenta."
      href="/dashboard"
      label="Volver a mi panel"
    />
  );
}
