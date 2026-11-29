"use client";

import { useEffect } from "react";
import { hasExpiredEmailLink } from "@/lib/auth/expired-email-link";

export default function ExpiredEmailRedirect() {
  useEffect(() => {
    if (hasExpiredEmailLink(new URL(window.location.href))) {
      window.location.replace("/auth/enlace-vencido");
    }
  }, []);

  return null;
}
