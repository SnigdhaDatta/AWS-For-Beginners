import Gallery from "./Gallery";
import { MAX_UPLOAD_MB, friendlyError, listImages, settingsProblem } from "@/lib/s3";
import type { GalleryImage } from "@/lib/s3";

// Always read the bucket when the page is opened, never at build time.
export const dynamic = "force-dynamic";

export default async function Page() {
  let images: GalleryImage[] = [];
  let error: string | null = settingsProblem();

  if (!error) {
    try {
      images = await listImages();
    } catch (err) {
      console.error("Could not list images:", err);
      error = friendlyError(err);
    }
  }

  return <Gallery images={images} error={error} maxMb={MAX_UPLOAD_MB} />;
}
