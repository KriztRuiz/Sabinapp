import { NotFoundView } from "@/components/not-found-view";

export const metadata = { title: "Este negocio no está disponible | Sabinapp" };

export default function NotFound() {
  return (
    <NotFoundView
      title="Este negocio no está disponible"
      description="Puedes buscar otros negocios de Sabinas Hidalgo en el directorio."
      href="/negocios"
      label="Volver al directorio"
    />
  );
}
