import { NextResponse } from "next/server";

export const dynamic = "force-dynamic";

export function GET() {
  const commit = process.env.RENDER_GIT_COMMIT;
  // Only expose a public Git revision on the known beta deployment.
  if (process.env.RENDER_GIT_BRANCH !== "beta" || !commit || !/^[a-f0-9]{40}$/i.test(commit)) {
    return new NextResponse(null, { status: 404, headers: { "Cache-Control": "no-store" } });
  }
  return NextResponse.json(
    { commit: commit.slice(0, 7) },
    { headers: { "Cache-Control": "no-store" } },
  );
}
