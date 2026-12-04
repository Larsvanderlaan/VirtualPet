import assert from "node:assert/strict";
import test from "node:test";
import { Scene } from "../public/scene.js";

test("scene caches both growth variants, retries missing art, and never substitutes a different breed", async (t) => {
  const dimensions = { columns: 5, rows: 4 };
  const manifest = Object.fromEntries(["border-collie", "border-collie-puppy", "border-collie-run", "borzoi"]
    .map((name) => [name, dimensions]));
  const available = new Set(["border-collie-puppy", "yorkie"]);
  const queued = [];
  const navigatorDescriptor = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  const imageDescriptor = Object.getOwnPropertyDescriptor(globalThis, "Image");
  Object.defineProperty(globalThis, "navigator", {
    configurable: true,
    value: { serviceWorker: { ready: Promise.resolve({ active: { postMessage: (message) => queued.push(message) } }) } },
  });
  Object.defineProperty(globalThis, "Image", {
    configurable: true,
    value: class {
      async decode() {
        const name = this.src.split("/").at(-1).replace(".png", "");
        if (!available.has(name)) throw new Error("Art unavailable");
      }
    },
  });
  t.after(() => {
    if (navigatorDescriptor) Object.defineProperty(globalThis, "navigator", navigatorDescriptor);
    else delete globalThis.navigator;
    if (imageDescriptor) Object.defineProperty(globalThis, "Image", imageDescriptor);
    else delete globalThis.Image;
  });
  t.mock.method(globalThis, "fetch", async () => ({ ok: true, json: async () => manifest }));

  const scene = Object.assign(Object.create(Scene.prototype), {
    art: {},
    bed: { getAttribute: () => "" },
    canvas: { setAttribute: () => {} },
    paint: () => {},
  });
  const dog = { name: "Mabel", chosenBreed: "border-collie", experience: 5 };
  await scene.show(dog);
  assert.equal(scene.art[""].image.src, "/assets/dogs/border-collie-puppy.png");
  assert.equal(scene.artComplete, false);
  assert.deepEqual(queued[0].paths, [
    "/assets/dogs/border-collie.png", "/assets/dogs/border-collie-run.png",
    "/assets/dogs/border-collie-puppy.png", "/assets/beds/donut.png",
  ]);

  available.add("border-collie");
  available.add("border-collie-run");
  await scene.show(dog, true);
  assert.equal(scene.art[""].image.src, "/assets/dogs/border-collie.png");
  assert.equal(scene.artComplete, true);

  await scene.show({ name: "Juniper", chosenBreed: "borzoi", experience: 12 });
  assert.equal(scene.art[""], undefined);
  assert.equal(scene.artComplete, false);
});
