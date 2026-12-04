import { coatColors, coatLook, shadeCoat } from "./coat.js";
import { breedOf, breeds, defaultBreed, stageOf } from "./model.js";

const tile = 192;
const baseAtlas = { columns: 5, rows: 4 };
const atlasTypes = ["", "-run", "-walk", "-rest", "-moods"];
const images = new Map();
const imageLimit = 15;
const preferredRest = {
  "australian-shepherd": 3,
  "blue-heeler-mix": 3,
  "border-collie": 3,
  borzoi: 2,
  boxer: 2,
  corgi: 5,
  dachshund: 1,
  "golden-retriever": 2,
  "great-dane": 2,
  "italian-greyhound": 1,
  lab: 2,
  mastiff: 3,
  mixed: 2,
  pug: 3,
  sheepdog: 2,
  yorkie: 1,
};

const dogPath = (name) => "/assets/dogs/" + name + ".png";
let manifestRequest;

function getManifest() {
  if (!manifestRequest) {
    manifestRequest = fetch("/assets/dogs/manifest.json").then((r) => {
      if (!r.ok) throw new Error("Dog art isn't available.");
      return r.json();
    }).catch(() => {
      manifestRequest = undefined;
      return null;
    });
  }
  return manifestRequest;
}

function readImage(name) {
  let pending = images.get(name);
  if (pending) {
    images.delete(name);
  } else {
    const img = new Image();
    img.src = dogPath(name);
    pending = img.decode().then(() => img).catch(() => {
      if (images.get(name) === pending) images.delete(name);
      return null;
    });
  }
  images.set(name, pending);
  if (images.size > imageLimit) images.delete(images.keys().next().value);
  return pending;
}

async function readAtlases(name, manifest, types) {
  const entries = await Promise.all(types.map(async (type) => {
    const key = name + type;
    const file = manifest?.[key] ?? (type ? null : baseAtlas);
    const image = file ? await readImage(key) : null;
    return [type, image ? { image, ...file } : null];
  }));
  return Object.fromEntries(entries);
}

async function readArt(pet, previewOnly = false) {
  const breed = breedOf(pet);
  const stage = stageOf(pet);
  const manifest = await getManifest();
  const puppyName = breed + "-puppy";
  const name = stage === 0 && manifest?.[puppyName] ? puppyName : breed;
  const types = previewOnly ? [""] : atlasTypes;

  if (!previewOnly && manifest && navigator.serviceWorker) {
    const paths = [breed, puppyName].flatMap((variant) => atlasTypes
      .filter((type) => manifest[variant + type]).map((type) => dogPath(variant + type)));
    paths.push("/assets/beds/" + bedName(pet) + ".png");
    void navigator.serviceWorker.ready.then((registration) => registration.active?.postMessage({ kind: "cache-dog", paths }));
  }

  let art = await readAtlases(name, manifest, types);
  const complete = !!manifest && !!art[""] && types.every((type) => !manifest[name + type] || !!art[type]);
  if (!art[""]) {
    const alternate = name === puppyName ? breed : puppyName;
    if (manifest?.[alternate]) art = await readAtlases(alternate, manifest, types);
  }
  const colors = coatColors(breed, stage, coatLook(pet));
  if (colors) {
    for (const atlas of Object.values(art)) {
      if (!atlas) continue;
      atlas.colors = colors;
      atlas.cells = new Map();
    }
  }
  return { art, complete };
}

function drawCell(context, atlas, index, x, y, size) {
  if (!atlas) return;
  const sourceX = (index % atlas.columns) * tile;
  const sourceY = Math.floor(index / atlas.columns) * tile;
  if (!atlas.colors) {
    context.drawImage(atlas.image, sourceX, sourceY, tile, tile, x, y, size, size);
    return;
  }
  let frame = atlas.cells.get(index);
  if (!frame) {
    frame = document.createElement("canvas");
    frame.width = frame.height = tile;
    const pixels = frame.getContext("2d", { willReadFrequently: true });
    pixels.drawImage(atlas.image, sourceX, sourceY, tile, tile, 0, 0, tile, tile);
    const original = pixels.getImageData(0, 0, tile, tile);
    shadeCoat(original.data, atlas.colors);
    pixels.putImageData(original, 0, 0);
    atlas.cells.set(index, frame);
  }
  context.drawImage(frame, x, y, size, size);
}

export async function preview(canvas, breed) {
  canvas.dataset.breed = breed;
  const { art } = await readArt({ chosenBreed: breed, experience: 0 }, true);
  if (canvas.dataset.breed !== breed) return;
  const context = canvas.getContext("2d");
  const { width, height } = canvas;
  context.clearRect(0, 0, width, height);
  const size = height * .95;
  drawCell(context, art[""], 0, (width - size) / 2, (height - size) / 2, size);
}

function bedName(pet) {
  return ["cloud", "donut", "saucer"].includes(pet?.chosenBed) ? pet.chosenBed : "donut";
}

function lerp(start, end, amount) {
  return start + amount * (end - start);
}

function ease(amount) {
  return amount * amount * (3 - 2 * amount);
}

class Motion {
  constructor(action, fraction, start = performance.now()) {
    this.action = action;
    this.fraction = fraction;
    this.start = start;
  }
}

export class Scene {
  constructor(canvas, { room, target, ball, bed, bowl, heart }) {
    this.canvas = canvas;
    this.room = room;
    this.target = target;
    this.ball = ball;
    this.bed = bed;
    this.bowl = bowl;
    this.heart = heart;
    this.context = canvas.getContext("2d");
    this.prefs = matchMedia("(prefers-reduced-motion: reduce)");
    this.fraction = .46;
    this.direction = 1;
    this.motion = null;
    this.art = {};
    this.size = new ResizeObserver(() => this.resize());
    this.size.observe(canvas);
    this.resize();
    requestAnimationFrame((time) => this.tick(time));
  }

  show(pet, retryMissingArt = false) {
    const displayed = pet ?? { name: "Yorkie preview", chosenBreed: defaultBreed, experience: 0 };
    const breed = breedOf(displayed);
    const style = [breed, stageOf(displayed), coatLook(displayed)].join("/");
    this.pet = displayed;
    const newBed = "/assets/beds/" + bedName(displayed) + ".png";
    if (this.bed.getAttribute("src") !== newBed) this.bed.src = newBed;
    this.canvas.setAttribute("aria-label", pet ? pet.name : "Yorkie preview");
    if (style === this.style && (!retryMissingArt || this.artComplete)) return;
    if (this.breed !== breed) {
      this.art = {};
      this.breed = breed;
    }
    this.style = style;
    this.artComplete = false;
    const request = readArt(displayed);
    this.artRequest = request;
    return request.then(({ art, complete }) => {
      if (this.artRequest !== request) return;
      this.artComplete = complete;
      if (art[""]) this.art = art;
      this.paint(performance.now());
    });
  }

  resize() {
    const { width, height } = this.canvas.getBoundingClientRect();
    this.w = width;
    this.h = height;
    const dpr = Math.min(2.5, window.devicePixelRatio);
    this.canvas.width = Math.round(width * dpr);
    this.canvas.height = Math.round(height * dpr);
    this.context.setTransform(dpr, 0, 0, dpr, 0, 0);
    this.context.imageSmoothingQuality = "high";
    this.paint(performance.now());
  }

  play(action) {
    this.motion = new Motion(action, this.fraction);
    if (action === "fetch") this.motion.goal = this.fraction >= .53 ? .23 : .77;
    if (action === "sleep") this.motion.goal = .50;
  }

  tick(time) {
    if (!document.hidden && time - (this.paintedAt ?? 0) >= 32) {
      this.paint(time);
      this.paintedAt = time;
    }
    requestAnimationFrame((next) => this.tick(next));
  }

  paint(time) {
    const w = this.w, h = this.h;
    if (!w || !h || !this.pet) return;
    const breed = breedOf(this.pet);
    const [, scale, pace] = breeds[breed];
    const reduced = this.prefs.matches;
    const size = Math.min(w * .63, h * .77) * scale * (stageOf(this.pet) === 0 ? .91 : 1);
    const foot = h * .843;
    let atlas = this.art[""];
    let cell = 0;
    let ballX, ballY, bowlX;
    let heart = false;
    let sleeping = this.pet.quiet === true;
    const motion = this.motion;
    const t = motion ? Math.max(0, (time - motion.start) / 1000) : 0;
    const tCycle = time / 1000;

    if (motion?.action === "fetch" && t < 2.38) {
      const { fraction, goal } = motion;
      if (t < .44) {
        const flight = t / .44;
        this.direction = Math.sign(goal - fraction);
        ballX = lerp(.50, goal, flight);
        ballY = foot - 10 - (reduced ? 0 : h * .27 * Math.sin(Math.PI * flight));
        cell = 17;
      } else if (t < 1.27) {
        const progress = ease((t - .44) / .83);
        const stop = goal - this.direction * size / w * .27;
        this.fraction = lerp(fraction, stop, progress);
        ballX = goal;
        ballY = foot - 10;
        if (!reduced && this.art["-run"]) {
          atlas = this.art["-run"];
          cell = Math.floor(t * pace * 5) % (atlas.columns * atlas.rows);
        } else if (!reduced) cell = Math.floor(t * pace * 2) % 2 ? 1 : 2;
      } else if (t < 1.47) {
        cell = 8;
      } else {
        this.direction = Math.sign(fraction - goal);
        const stop = goal + this.direction * size / w * .27;
        const progress = ease((t - 1.47) / .91);
        this.fraction = lerp(stop, fraction, progress);
        cell = 3;
      }
    } else if (motion?.action === "feed" && t < 1.80) {
      bowlX = this.fraction * w + this.direction * size * .285;
      cell = t < .28 ? 0 : t < 1.45 ? 8 : 18;
    } else if (motion?.action === "pet" && t < 1.15) {
      heart = true;
      cell = reduced ? 16 : 10 + Math.round(2 + 2 * Math.sin(t * 18));
      const smile = this.art["-moods"];
      if (smile && !reduced && t >= .14 && t < .60) {
        atlas = smile;
        cell = Math.min(smile.columns - 1, Math.floor((t - .14) * 15));
      }
    } else if (motion?.action === "sleep" && t < .95 && !reduced) {
      this.fraction = lerp(motion.fraction, motion.goal, ease(Math.min(1, t / .70)));
      if (Math.abs(motion.fraction - motion.goal) > .02) this.direction = Math.sign(motion.goal - motion.fraction);
      sleeping = false;
      if (t < .70 && this.art["-walk"]) {
        atlas = this.art["-walk"];
        cell = Math.floor(t * pace * 4) % (atlas.columns * atlas.rows);
      } else cell = 5;
    } else if (motion?.action === "wake" && t < .70 && !reduced) {
      cell = 4;
    } else {
      if (motion?.action === "fetch") this.fraction = motion.fraction;
      if (motion?.action === "sleep") this.fraction = .50;
      this.motion = null;
      if (sleeping) {
        this.fraction = .50;
        if (this.art["-rest"] && preferredRest[breed] < this.art["-rest"].columns) {
          atlas = this.art["-rest"];
          cell = preferredRest[breed];
        } else cell = 7;
      } else if (!reduced && tCycle % 4.9 > 4.68) cell = 16;
    }

    this.room.dataset.sleep = String(sleeping);
    this.bed.hidden = !sleeping && motion?.action !== "sleep";
    const context = this.context;
    context.clearRect(0, 0, w, h);
    const x = this.fraction * w;
    const baseline = foot - (sleeping ? h * .023 : 0);
    const breath = sleeping && !reduced ? .994 + .006 * Math.sin(tCycle * 2.25) : 1;
    const slope = size * .04;

    if (atlas) {
      context.save();
      const gradient = context.createRadialGradient(x, baseline + 2, size * .03, x, baseline + 2, size * .31);
      gradient.addColorStop(0, "#5331272e");
      gradient.addColorStop(1, "#53312700");
      context.translate(x, baseline + 2);
      context.scale(1, .23);
      context.translate(-x, -(baseline + 2));
      context.fillStyle = gradient;
      context.fillRect(x - size * .31, baseline - size * .31, size * .62, size * .62);
      context.restore();

      context.save();
      context.translate(x, baseline);
      context.scale(this.direction, breath);
      drawCell(context, atlas, cell, -size / 2, -size + slope, size);
      context.restore();
    }

    this.target.style.left = Math.min(w - size * .7, Math.max(0, x - size * .35)) + "px";
    this.target.style.top = baseline - size * .79 + "px";
    this.target.style.width = size * .70 + "px";
    this.target.style.height = size * .75 + "px";
    this.ball.hidden = ballX == null;
    this.bowl.hidden = bowlX == null;
    this.heart.hidden = !heart;
    if (ballX != null) this.position(this.ball, ballX * w, ballY);
    if (bowlX != null) this.position(this.bowl, bowlX, foot - 1);
    if (heart) this.position(this.heart, x, baseline - size * .72 - (reduced ? 0 : t * 18));
  }

  position(element, x, y) {
    element.style.left = x + "px";
    element.style.top = y + "px";
  }
}
