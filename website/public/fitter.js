// Makes manga fit the Kindle's screen, away from the page so nothing stutters: the empty border goes,
// every page gets as big as the screen and no bigger, greys are stretched to full ink and paper. The
// files get smaller and the Kindle has nothing left to work out.
import { chapters, pack, unzip } from "./files.js";
import { edges, lightness, resize, tones } from "./greys.js";

async function page(blob, W, H) {
  const img = await createImageBitmap(blob), w = img.width, h = img.height;
  // Made for this screen already, by this or something like it: not touched again.
  if (w <= W + 8 && h <= H + 8 && (w >= W * 0.93 || h >= H * 0.93)) { img.close(); return blob; }
  const x = new OffscreenCanvas(w, h).getContext("2d", { willReadFrequently: true });
  x.drawImage(img, 0, 0); img.close();
  const g = lightness(x.getImageData(0, 0, w, h).data, w * h), box = edges(g, w, h), k = Math.min(W / box.w, H / box.h, 2), iw = Math.max(1, Math.round(box.w * k)), ih = Math.max(1, Math.round(box.h * k));
  const out = tones(resize(g, w, h, box, iw, ih), { top: 255 }), c = new OffscreenCanvas(iw, ih), y = c.getContext("2d"), d = y.createImageData(iw, ih), p = new Uint32Array(d.data.buffer);
  for (let i = 0; i < out.length; i++) p[i] = 0xff000000 | (Math.round(out[i]) * 0x010101);
  y.putImageData(d, 0, 0);
  const made = await c.convertToBlob({ type: "image/jpeg", quality: 0.86 });
  return made.size < blob.size || w > W * 1.3 || h > H * 1.3 ? made : blob;
}

onmessage = async ({ data: { file, W, H } }) => {
  try {
    const zip = await unzip(file), parts = chapters(zip.names), all = parts.reduce((n, c) => n + c.pages.length, 0), out = [];
    if (!all) throw new Error("no pages");
    let done = 0;
    for (const c of parts) {
      const files = [];
      for (const name of c.pages) {
        const from = await zip.read(name);
        let made = from;
        try { made = await page(new Blob([from], { type: "image/" + name.split(".").pop().toLowerCase().replace("jpg", "jpeg") }), W, H); } catch {} // a page that can't be read goes as it is
        files.push({ name: `${String(files.length + 1).padStart(4, "0")}.${made === from || made.type !== "image/jpeg" ? name.split(".").pop().toLowerCase() : "jpg"}`, blob: made });
        postMessage({ done: ++done, all });
      }
      out.push({ label: c.label, blob: await pack(files) });
    }
    postMessage({ out });
  } catch (e) { postMessage({ error: e.message }); }
};
