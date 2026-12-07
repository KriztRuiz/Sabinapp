// app/layout.tsx

import type { Metadata } from "next";
import "./globals.css";
import SpanishFormValidation from "@/components/spanish-form-validation";

export const metadata: Metadata = {
  title: "Sabinapp",
  description: "Directorio local de negocios de Sabinas Hidalgo",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="es">
      <body>
        <SpanishFormValidation />
        {children}
      </body>
    </html>
  );
}