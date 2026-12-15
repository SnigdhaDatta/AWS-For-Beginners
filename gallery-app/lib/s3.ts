// Everything the gallery needs from S3 lives here.
//
// The app runs on EC2 and talks to S3 through an IAM role, so there are no
// passwords or access keys in this code. The AWS library finds the role by itself.
//
// Settings come from two environment variables (start.sh sets them for you):
//   BUCKET_NAME   the S3 bucket that holds the images
//   AWS_REGION    the Region of that bucket, for example ap-south-1

import {
  DeleteObjectCommand,
  GetObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";

export const MAX_UPLOAD_MB = 2;
export const MAX_UPLOAD_BYTES = MAX_UPLOAD_MB * 1024 * 1024;

export const ALLOWED_TYPES: Record<string, string> = {
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".png": "image/png",
};

const MAX_IMAGES_SHOWN = 60;
const LINK_SECONDS = 3600; // image links stay valid for 1 hour, then the page makes new ones

export interface GalleryImage {
  key: string;
  name: string;
  url: string;
}

interface Settings {
  bucket: string;
  region: string;
}

export function getSettings(): Settings {
  return {
    bucket: (process.env.BUCKET_NAME || "").trim(),
    region: (process.env.AWS_REGION || "").trim(),
  };
}

// Returns a plain-language message if the app is not set up yet.
export function settingsProblem(): string | null {
  const { bucket, region } = getSettings();
  if (!bucket || !region) {
    return (
      "The app does not know your bucket yet. Stop it, then start it again with " +
      "./start.sh YOUR-BUCKET-NAME YOUR-REGION"
    );
  }
  return null;
}

function createClient(): S3Client {
  const { region } = getSettings();
  return new S3Client({ region });
}

export function extensionOf(name: string): string {
  const dot = name.lastIndexOf(".");
  return dot === -1 ? "" : name.slice(dot).toLowerCase();
}

export function isAllowedExtension(ext: string): boolean {
  return Object.prototype.hasOwnProperty.call(ALLOWED_TYPES, ext);
}

// Keep only safe characters, so a file name can never cause trouble.
export function makeSafeName(name: string): string {
  const base = String(name).split(/[\\/]/).pop() || "image";
  const clean = base
    .replace(/[^A-Za-z0-9._-]+/g, "-")
    .replace(/^[.-]+/, "")
    .slice(-80);
  return clean || "image";
}

// Only allow deleting keys that look like images we stored ourselves.
export function isSafeImageKey(key: string): boolean {
  if (!key || key.length > 200) return false;
  if (key.startsWith("/") || key.includes("..") || key.includes("\\")) return false;
  if (/[\u0000-\u001f]/.test(key)) return false;
  return isAllowedExtension(extensionOf(key));
}

// Check the first bytes of the file, so a renamed file is not accepted as an image.
export function looksLikeImage(bytes: Uint8Array, ext: string): boolean {
  if (ext === ".jpg" || ext === ".jpeg") {
    return bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  }
  if (ext === ".png") {
    const signature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
    return bytes.length > 8 && signature.every((value, i) => bytes[i] === value);
  }
  return false;
}

// Show a tidy name: drop the timestamp the app adds when it saves a file.
function cleanName(key: string): string {
  return key.replace(/^\d{10}-/, "");
}

// Turn an AWS error into a message a beginner can act on.
export function friendlyError(err: unknown): string {
  let name = "";
  if (err && typeof err === "object") {
    const e = err as { name?: unknown; Code?: unknown };
    if (typeof e.name === "string") name = e.name;
    else if (typeof e.Code === "string") name = e.Code;
  }
  if (["AccessDenied", "AllAccessDisabled", "Forbidden"].includes(name)) {
    return (
      "Access denied. Check that the IAM role is attached to this EC2 instance " +
      "and that it allows S3 access."
    );
  }
  if (name === "NoSuchBucket") {
    return "The bucket was not found. Check the bucket name and the Region.";
  }
  if (
    ["PermanentRedirect", "AuthorizationHeaderMalformed", "IllegalLocationConstraintException"].includes(
      name
    )
  ) {
    return "The Region does not match the bucket. Check the Region you started the app with.";
  }
  if (["CredentialsProviderError", "InvalidAccessKeyId", "UnrecognizedClientException"].includes(name)) {
    return "The app could not find AWS permissions. Attach the IAM role to this EC2 instance, then reload the page.";
  }
  return "Something went wrong while talking to S3. Check app.log for details.";
}

export async function listImages(): Promise<GalleryImage[]> {
  const { bucket } = getSettings();
  const s3 = createClient();

  const found: { Key?: string; LastModified?: Date }[] = [];
  let token: string | undefined;
  do {
    const page = await s3.send(
      new ListObjectsV2Command({ Bucket: bucket, ContinuationToken: token })
    );
    for (const obj of page.Contents || []) {
      if (!obj.Key || obj.Key.endsWith("/")) continue;
      if (isAllowedExtension(extensionOf(obj.Key))) found.push(obj);
    }
    token = page.IsTruncated ? page.NextContinuationToken : undefined;
  } while (token);

  found.sort(
    (a, b) => (b.LastModified?.getTime() ?? 0) - (a.LastModified?.getTime() ?? 0)
  );

  return Promise.all(
    found.slice(0, MAX_IMAGES_SHOWN).map(async (obj) => ({
      key: obj.Key as string,
      name: cleanName(obj.Key as string),
      url: await getSignedUrl(
        s3,
        new GetObjectCommand({ Bucket: bucket, Key: obj.Key }),
        { expiresIn: LINK_SECONDS }
      ),
    }))
  );
}

export async function saveImage(
  safeName: string,
  bytes: Uint8Array,
  contentType: string
): Promise<string> {
  const { bucket } = getSettings();
  const key = `${Math.floor(Date.now() / 1000)}-${safeName}`;
  await createClient().send(
    new PutObjectCommand({
      Bucket: bucket,
      Key: key,
      Body: bytes,
      ContentType: contentType,
    })
  );
  return key;
}

export async function deleteImage(key: string): Promise<void> {
  const { bucket } = getSettings();
  await createClient().send(
    new DeleteObjectCommand({ Bucket: bucket, Key: key })
  );
}
