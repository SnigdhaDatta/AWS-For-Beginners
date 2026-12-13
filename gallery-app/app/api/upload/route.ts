import {
  ALLOWED_TYPES,
  MAX_UPLOAD_BYTES,
  MAX_UPLOAD_MB,
  extensionOf,
  friendlyError,
  isAllowedExtension,
  looksLikeImage,
  makeSafeName,
  saveImage,
  settingsProblem,
} from "@/lib/s3";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function fail(message: string, status: number): Response {
  return Response.json({ error: message }, { status });
}

export async function POST(request: Request): Promise<Response> {
  const problem = settingsProblem();
  if (problem) return fail(problem, 500);

  // Stop very large uploads before reading them.
  const declared = Number(request.headers.get("content-length") || 0);
  if (declared > MAX_UPLOAD_BYTES + 64 * 1024) {
    return fail(`That image is larger than ${MAX_UPLOAD_MB} MB. Choose a smaller one.`, 413);
  }

  let form: FormData;
  try {
    form = await request.formData();
  } catch {
    return fail("Choose an image first, then select Upload image.", 400);
  }

  const file = form.get("image");
  if (!file || typeof file === "string" || !(file as File).name) {
    return fail("Choose an image first, then select Upload image.", 400);
  }

  const upload = file as File;
  const safeName = makeSafeName(upload.name);
  const ext = extensionOf(safeName);
  if (!isAllowedExtension(ext)) {
    return fail("Only JPG and PNG images can be uploaded.", 400);
  }

  if (upload.size > MAX_UPLOAD_BYTES) {
    return fail(`That image is larger than ${MAX_UPLOAD_MB} MB. Choose a smaller one.`, 413);
  }

  const bytes = new Uint8Array(await upload.arrayBuffer());
  if (!looksLikeImage(bytes, ext)) {
    return fail("That file is not a real JPG or PNG image.", 400);
  }

  try {
    await saveImage(safeName, bytes, ALLOWED_TYPES[ext]);
  } catch (err) {
    console.error("Upload failed:", err);
    return fail(friendlyError(err), 502);
  }

  return Response.json({ name: safeName });
}
