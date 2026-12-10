import {
  deleteImage,
  friendlyError,
  isSafeImageKey,
  settingsProblem,
} from "@/lib/s3";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function fail(message: string, status: number): Response {
  return Response.json({ error: message }, { status });
}

export async function DELETE(request: Request): Promise<Response> {
  const problem = settingsProblem();
  if (problem) return fail(problem, 500);

  const key = new URL(request.url).searchParams.get("key") || "";
  if (!isSafeImageKey(key)) {
    return fail("That image cannot be deleted because its name looks wrong.", 400);
  }

  try {
    await deleteImage(key);
  } catch (err) {
    console.error("Delete failed:", err);
    return fail(friendlyError(err), 502);
  }

  return Response.json({ ok: true, key });
}
