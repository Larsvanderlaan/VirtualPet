import { createHash } from "node:crypto";
import { copyFile, mkdir, readFile, readdir, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";
import { breeds } from "./public/model.js";

const root = new URL("../", import.meta.url);
const publicRoot = new URL("./public/", import.meta.url);
const spriteSource = new URL("Resources/PetSprites/", root);
const bedSource = new URL("Resources/Beds/", root);
const dogDirectory = new URL("assets/dogs/", publicRoot);
const bedDirectory = new URL("assets/beds/", publicRoot);
const available = new Set(await readdir(spriteSource));
const atlasNames = ["", "-walk", "-run", "-rest", "-moods"];
const manifest = {};
const hash = createHash("sha256");

// The PWA loads the same frame atlases as the Mac app. Generated copies
// live in the deploy directory and are never checked in twice.
async function include(name, from, to) {
  const image = await readFile(new URL(name, from));
  hash.update(image);
  await copyFile(new URL(name, from), new URL(name, to));
  return { columns: image.readUInt32BE(16) / 192, rows: image.readUInt32BE(20) / 192 };
}

await mkdir(dogDirectory, { recursive: true });
await mkdir(bedDirectory, { recursive: true });

for (const breed of Object.keys(breeds)) {
  for (const variant of ["", "-puppy"]) {
    const base = breed + variant;
    const file = base + ".png";
    if (!available.has(file) && !variant) throw new Error("Missing breed art: " + file);
    if (!available.has(file)) continue;
    for (const suffix of atlasNames) {
      const name = base + suffix + ".png";
      if (!available.has(name)) continue;
      const dimensions = await include(name, spriteSource, dogDirectory);
      if (!Number.isInteger(dimensions.columns) || !Number.isInteger(dimensions.rows)) {
        throw new Error("Unexpected tile dimensions in " + name);
      }
      manifest[base + suffix] = dimensions;
    }
  }
}
for (const bed of ["cloud", "donut", "saucer"]) {
  await include(bed + ".png", bedSource, bedDirectory);
}

const icon = fileURLToPath(new URL("Resources/Brand/Pawalong.png", root));
for (const size of [192, 512]) {
  const output = fileURLToPath(new URL("assets/icon-" + size + ".png", publicRoot));
  execFileSync("/usr/bin/sips", ["-z", String(size), String(size), icon, "--out", output]);
  hash.update(await readFile(output));
}
await writeFile(new URL("manifest.json", dogDirectory), JSON.stringify(manifest) + "\n");
for (const name of ["index.html", "style.css", "model.js", "coat.js", "scene.js", "app.js", "manifest.webmanifest", "sw.js"]) {
  hash.update(await readFile(new URL(name, publicRoot)));
}
const cache = hash.digest("hex").slice(0, 16);
await writeFile(new URL("assets/version.js", publicRoot), "self.virtualPetVersion = " + JSON.stringify(cache) + ";\n");
console.log("Prepared " + Object.keys(manifest).length + " Mac sprite atlases in " + fileURLToPath(dogDirectory));
