import {
  activate, append, breedOf, breeds, canRecoverAutomatically, confirmSync, defaultBreed, disconnectAccount,
  initialState, mergeAccount, newPet, now, referenceEpoch, stageOf, transact,
} from "./model.js";
import { preview, Scene } from "./scene.js";

const get = (id) => document.getElementById(id);
const settings = get("settings-dialog");
const adoption = get("adopt-dialog");
const group = get("dog-picker");
const canvas = get("dog-canvas");
const target = get("dog-target");
const caption = get("room-caption");
const scene = new Scene(canvas, {
  room: get("room"), target, ball: get("ball"), bed: get("bed"), bowl: get("bowl"), heart: get("heart"),
});
const phases = ["Puppy", "Young dog", "Adult"];
const calendarDate = new Intl.DateTimeFormat(undefined, { month: "short", day: "numeric", year: "numeric" });
const interval = 45_000;
const batchLimit = 25;
const standalone = matchMedia("(display-mode: standalone)").matches || navigator.standalone;
const iPhone = /iPhone|iPod/.test(navigator.userAgent);
const notices = typeof BroadcastChannel === "function" ? new BroadcastChannel("virtualpet-game") : null;
let state = initialState();
let stateLoaded = false;
let newStatus = "Saved on this device.";
let lostSession = false;
let authInProgress = false;
let syncing;
let refresh;
let statusUntil = 0;

const current = () => state.dogs.find((dog) => dog.id === state.active);
const sameAccount = (first, second) => first.linked === second.linked && first.accountID === second.accountID;

async function save(update) {
  state = await transact(update);
  notices?.postMessage("state");
  render();
  return state;
}

function localError(error) {
  setStatus("Couldn’t save on this device. " + error.message);
}

async function api(path, data) {
  const response = await fetch("/api/" + path, {
    method: "POST",
    credentials: "same-origin",
    cache: "no-store",
    headers: { "Content-Type": "application/json", "X-VirtualPet-Web": "1" },
    body: JSON.stringify(data),
  });
  const type = response.headers.get("Content-Type") ?? "";
  const body = type.includes("json") ? await response.json() : {};
  if (!response.ok || !type.includes("json")) {
    const error = new Error(body.error || "Sync is unavailable. Try again when you’re online.");
    error.status = response.status;
    throw error;
  }
  return body;
}

function setStatus(text) {
  newStatus = text;
  get("sync-status").textContent = text;
}

function syncSoon(wait = 280) {
  clearTimeout(refresh);
  if (!state.linked || lostSession || authInProgress) return;
  refresh = setTimeout(() => { void sync(); }, wait);
}

async function sync() {
  if (syncing || !state.linked || lostSession || authInProgress) return syncing;
  if (!navigator.onLine) {
    setStatus("Offline. Changes will sync when you reconnect.");
    return;
  }
  syncing = (async () => {
    const starting = await transact();
    if (!starting.linked) return;
    const submitted = starting.outbox.slice(0, batchLimit);
    const snapshot = await api("sync", { accountID: starting.accountID, ops: submitted });
    if (starting.accountID && snapshot.accountID !== starting.accountID) {
      const error = new Error("This device is linked to a different Pawalong account.");
      error.status = 401;
      throw error;
    }
    await save((latest) => sameAccount(latest, starting) ?
      { ...confirmSync(latest, snapshot, submitted), accountID: snapshot.accountID ?? latest.accountID } : latest);
    setStatus(state.outbox.length ? "Syncing your changes…" : "Up to date on this device.");
  })().catch((error) => {
    lostSession = error.status === 401 || error.status === 409;
    setStatus(lostSession ? "Link your account again to sync your saved changes." :
      "Sync paused. Your changes are saved on this device.");
    render();
  }).finally(() => { syncing = undefined; });
  await syncing;
  if (state.outbox.length && newStatus === "Syncing your changes…") syncSoon(0);
}

function describe(pet) {
  const name = breeds[breedOf(pet)][0];
  const phase = phases[stageOf(pet)];
  if (pet.adoptedAt == null) return name + " · " + phase;
  const date = new Date((pet.adoptedAt + referenceEpoch) * 1000);
  const timestamp = Number.isNaN(date.getTime()) ? "" :
    " · Adopted " + calendarDate.format(date);
  return name + " · " + phase + timestamp;
}

function showHistory(dog) {
  const id = dog?.id.toLowerCase();
  const entries = (state.profile.memories ?? []).filter((memory) =>
    id && [memory.homeID, memory.guestID].some((member) => member.toLowerCase() === id)).slice(0, 8);
  get("dog-history").hidden = !entries.length;
  get("history-list").replaceChildren(...entries.map((memory) => {
    const item = document.createElement("li");
    const friend = memory.homeID.toLowerCase() === id ? memory.guest : memory.home;
    const date = new Date((memory.date + referenceEpoch) * 1000);
    item.textContent = (friend?.name ?? "Playdate") +
      (Number.isNaN(date.getTime()) ? "" : " · " + calendarDate.format(date));
    return item;
  }));
}

function render() {
  const dog = current();
  const pet = dog?.pet;
  const mood = get("mood");
  const label = get("dog-name");
  if (pet) label.textContent = pet.name;
  else {
    const pieces = [document.createTextNode("A dog of"), document.createElement("br"), document.createTextNode("your own.")];
    label.replaceChildren(...pieces);
  }
  get("dog-description").textContent = pet ? describe(pet) : "Your little companion";
  mood.hidden = !pet;
  mood.textContent = pet?.quiet ? "Asleep" :
    pet && now() - pet.lastMeal < 45 * 60 ? "Well fed" : "Ready to play";
  if (performance.now() >= statusUntil) {
    caption.textContent = pet ? pet.quiet ? pet.name + " is asleep." : "Tap or stroke " + pet.name + " to pet." :
      "Adopt a dog or bring yours over from your Mac.";
  }
  get("welcome").hidden = !!pet;
  const installWelcome = get("install-welcome");
  if (installWelcome) {
    installWelcome.hidden = !(stateLoaded && iPhone && !standalone && !state.linked && !state.dogs.length);
  }
  get("controls").hidden = !pet;
  target.hidden = !pet || !!pet.quiet;
  target.setAttribute("aria-label", pet ? "Pet " + pet.name : "Pet your dog");
  get("pet").disabled = get("feed").disabled = get("fetch").disabled = !!pet?.quiet;
  get("sleep-label").textContent = pet?.quiet ? "Wake up" : "Bedtime";
  const items = state.dogs.map(({ id, pet: dogPet }) => new Option(dogPet.name + " · " + breeds[breedOf(dogPet)][0], id));
  group.replaceChildren(...items);
  if (dog) group.value = dog.id;
  get("not-linked").hidden = state.linked && !lostSession;
  get("linked").hidden = !state.linked || lostSession;
  get("new-account").hidden = state.linked && lostSession;
  get("keep-local").hidden = !state.linked || !lostSession;
  get("widget-settings").hidden = !state.linked || lostSession || !pet;
  get("widget-revoke").hidden = !state.linked || lostSession || !pet;
  get("install-setting").hidden = !!standalone;
  if (dog?.id !== render.dogID) {
    scene.motion = null;
    render.dogID = dog?.id;
  }
  scene.show(pet);
  showHistory(dog);
}

function announce(text) {
  caption.textContent = text;
  statusUntil = performance.now() + 2500;
  clearTimeout(announce.timer);
  announce.timer = setTimeout(render, 2600);
}

function modal(dialog) {
  if (!dialog.open) dialog.showModal();
}

document.querySelectorAll("[data-close]").forEach((button) => {
  button.addEventListener("click", () => get(button.dataset.close).close());
});
get("open-first-adoption").addEventListener("click", startAdoption);
get("open-adoption").addEventListener("click", startAdoption);
get("open-settings").addEventListener("click", () => modal(settings));
get("link-first").addEventListener("click", () => {
  modal(settings);
  get("link-code").focus();
});
for (const [value, [label]] of Object.entries(breeds)) get("breed").add(new Option(label, value));
get("breed").value = defaultBreed;

function startAdoption() {
  get("adopt-name").value = "";
  modal(adoption);
  refreshPreview();
}

function refreshPreview() {
  const breed = get("breed").value;
  const surface = get("adopt-preview");
  surface.setAttribute("aria-label", breeds[breed][0] + " puppy preview");
  void preview(surface, breed);
}

get("breed").addEventListener("change", refreshPreview);
get("adopt-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const nameInput = get("adopt-name");
  const name = nameInput.value.trim().normalize("NFC");
  if (![...name].length || [...name].length > 28 || /[\p{Cc}\p{Zl}\p{Zp}]/u.test(name)) {
    nameInput.setCustomValidity("Use a name between 1 and 28 characters.");
    nameInput.reportValidity();
    return;
  }
  const id = crypto.randomUUID();
  const pet = newPet(name, get("breed").value, get("gender").value);
  try {
    await save((latest) => activate(append(latest, { id: crypto.randomUUID(), kind: "create", dogID: id, pet }), id));
    adoption.close();
    announce("Welcome home, " + name + "!");
    syncSoon();
  } catch (error) { localError(error); }
});
get("adopt-name").addEventListener("input", (event) => event.currentTarget.setCustomValidity(""));

group.addEventListener("change", async () => {
  const selected = group.value;
  statusUntil = 0;
  try { await save((latest) => activate(latest, selected)); } catch (error) { localError(error); }
});

function petDog() {
  const dog = current();
  if (!dog || dog.pet.quiet) return;
  scene.play("pet");
  announce(dog.pet.name + " leans into your hand.");
}

let drag;
target.addEventListener("pointerdown", (event) => {
  if (event.button !== 0 || !event.isPrimary) return;
  drag = { id: event.pointerId, x: event.clientX, y: event.clientY, clock: 0 };
  target.setPointerCapture(event.pointerId);
});
target.addEventListener("pointermove", (event) => {
  if (event.pointerId !== drag?.id) return;
  if (Math.hypot(event.clientX - drag.x, event.clientY - drag.y) < 13) return;
  const time = performance.now();
  if (time - drag.clock > 240) {
    petDog();
    drag = { id: event.pointerId, x: event.clientX, y: event.clientY, clock: time };
  }
});
for (const type of ["pointerup", "pointercancel"]) target.addEventListener(type, () => { drag = undefined; });
target.addEventListener("click", petDog);
get("pet").addEventListener("click", petDog);

get("feed").addEventListener("click", () => { void care("feed"); });
get("sleep").addEventListener("click", () => { void care("bedtime"); });
get("fetch").addEventListener("click", () => {
  const dog = current();
  if (!dog || dog.pet.quiet) return;
  scene.play("fetch");
  announce(dog.pet.name + " is after the ball!");
});

async function care(kind) {
  const before = current();
  if (!before) return;
  const dogID = before.id;
  const id = crypto.randomUUID();
  const at = now();
  let action;
  try {
    await save((latest) => {
      const dog = latest.dogs.find((candidate) => candidate.id === dogID);
      if (!dog || (kind === "feed" && dog.pet.quiet)) return latest;
      if (kind === "feed") {
        action = "feed";
        return append(latest, { id, kind: "feed", dogID, at });
      }
      const quiet = !dog.pet.quiet;
      action = quiet ? "sleep" : "wake";
      return append(latest, { id, kind: "change", dogID, set: { quiet } });
    });
    if (action && current()?.id === dogID) {
      scene.play(action);
      const message = action === "feed" ? "Dinner is served." :
        action === "sleep" ? "Good night, " + before.pet.name + "." : before.pet.name + " is up.";
      announce(message);
    }
    syncSoon();
  } catch (error) { localError(error); }
}

async function connect(path, data) {
  const starting = await transact();
  if (path === "account" && starting.linked) throw new Error("This iPhone already has a sync account.");
  const credentials = await api(path, { ...data, accountID: starting.accountID });
  if (credentials.recoveryCode) {
    showSecret("Save this recovery code", credentials.recoveryCode);
  }
  const snapshot = await api("sync", { accountID: credentials.accountID, ops: [] });
  try {
    await save((latest) => {
      if (latest.accountID && latest.accountID !== snapshot.accountID) {
        throw new Error("This device has changes for a different account. Link that account to continue.");
      }
      // Reconnecting resumes the queued operations. A new link also checks
      // that it won't overwrite any dogs kept locally after disconnecting.
      const connected = latest.linked ?
        confirmSync(latest, snapshot, []) : mergeAccount(latest, snapshot);
      return { ...connected, accountID: snapshot.accountID };
    });
  } catch (error) {
    // A guarded revoke cannot sign out an unrelated account in another window.
    await api("session/revoke", { accountID: credentials.accountID }).catch(() => {});
    throw error;
  }
  lostSession = false;
  render();
  setStatus(state.outbox.length ? "Syncing your changes…" : "Up to date on this device.");
  return credentials.recoveryCode ?
    "Keep your recovery code somewhere private. It can reconnect a lost device." :
    "This iPhone is linked.";
}

function runAuth(task) {
  if (authInProgress) return;
  authInProgress = true;
  get("account-feedback").textContent = "Connecting…";
  const buttons = [...get("account").querySelectorAll("button")];
  buttons.forEach((button) => { button.disabled = true; });
  Promise.resolve().then(async () => {
    // Let an already-submitted batch finish under its original session.
    if (syncing) await syncing;
    const message = await task();
    get("account-feedback").textContent = message || "";
  }).catch((error) => {
    get("account-feedback").textContent = error.message;
  }).finally(() => {
    authInProgress = false;
    buttons.forEach((button) => { button.disabled = false; });
    syncSoon();
  });
}

get("link-form").addEventListener("submit", (event) => {
  event.preventDefault();
  const input = get("link-code");
  runAuth(async () => {
    const message = await connect("link/redeem", { code: input.value.trim() });
    input.value = "";
    return message;
  });
});
get("recovery-form").addEventListener("submit", (event) => {
  event.preventDefault();
  const input = get("recovery-code");
  runAuth(async () => {
    const message = await connect("recover", { recoveryCode: input.value.trim() });
    input.value = "";
    return message;
  });
});
get("new-account").addEventListener("click", () => { runAuth(() => connect("account", {})); });
get("link-other").addEventListener("click", () => {
  runAuth(async () => {
    const saved = await transact();
    if (!saved.linked) throw new Error("Link this iPhone before creating a device code.");
    const { code } = await api("link", { accountID: saved.accountID });
    showSecret("One-time link code", code);
    return "Enter this code on your other device.";
  });
});
get("sync-now").addEventListener("click", async () => {
  await sync();
  get("account-feedback").textContent = newStatus;
});

get("sign-out").addEventListener("click", () => {
  if (!confirm("Sign out and remove the synced dog copies from this iPhone? Your synced dogs stay in your account.")) return;
  runAuth(async () => {
    const saved = await transact();
    if (saved.outbox.length) throw new Error("Sync your pending changes before signing out.");
    await api("session/revoke", { accountID: saved.accountID });
    const signedOut = await save((latest) => {
      if (!sameAccount(latest, saved)) return latest;
      return disconnectAccount(latest.outbox.length ? latest : initialState());
    });
    setStatus("Saved on this device.");
    clearSecrets();
    return signedOut.dogs.length ? "Signed out. Your recent changes are saved on this iPhone." : "Signed out.";
  });
});

get("delete-account").addEventListener("click", () => {
  if (!confirm("Delete your Pawalong sync account and its cloud copy on all devices? This can’t be undone. The dogs on this iPhone will stay available for local play.")) return;
  runAuth(async () => {
    const saved = await transact();
    if (!saved.accountID) throw new Error("Sync this device before deleting the account.");
    await api("account/delete", { confirm: true, accountID: saved.accountID });
    await save((latest) => sameAccount(latest, saved) ? disconnectAccount(latest) : latest);
    setStatus("Saved on this device.");
    clearSecrets();
    return "Sync account deleted. Your dogs are still saved on this iPhone.";
  });
});

get("keep-local").addEventListener("click", () => {
  if (!state.linked || !lostSession) return;
  if (!confirm("Disconnect sync and keep your dogs, history, and changes on this iPhone?")) return;
  const starting = state;
  runAuth(async () => {
    let disconnected = false;
    await save((latest) => {
      if (!sameAccount(latest, starting)) return latest;
      disconnected = true;
      return disconnectAccount(latest);
    });
    if (!disconnected) throw new Error("The sync account changed in another window. Try again.");
    lostSession = false;
    setStatus("Saved on this device.");
    clearSecrets();
    return "Sync disconnected. Your dogs are still saved on this iPhone.";
  });
});

function showSecret(label, value) {
  get("account-secret").hidden = false;
  get("secret-label").textContent = label;
  get("secret-value").value = value;
}

async function copy(input, feedback) {
  const value = input.value;
  if (!value) return;
  try {
    await navigator.clipboard.writeText(value);
    feedback.textContent = "Copied.";
  } catch {
    input.focus();
    input.select();
    feedback.textContent = "Select and copy the code above.";
  }
}
get("copy-secret").addEventListener("click", () => copy(get("secret-value"), get("account-feedback")));
get("widget-copy").addEventListener("click", () => copy(get("widget-value"), get("widget-feedback")));

function clearSecrets() {
  get("account-secret").hidden = true;
  get("secret-value").value = "";
  get("widget-secret").hidden = true;
  get("widget-value").value = "";
}

settings.addEventListener("close", clearSecrets);

async function widgetRequest(task) {
  if (!current() || !state.linked || lostSession) return;
  const dog = current();
  const accountID = state.accountID;
  const revoke = get("widget-revoke");
  const create = get("widget-create");
  revoke.disabled = create.disabled = true;
  const feedback = get("widget-feedback");
  feedback.textContent = "Contacting Pawalong…";
  try {
    const message = await task(dog, accountID);
    feedback.textContent = message;
  } catch (error) {
    feedback.textContent = error.message;
  } finally {
    revoke.disabled = create.disabled = false;
  }
}
get("widget-create").addEventListener("click", () => widgetRequest(async (dog, accountID) => {
  await sync();
  const { token } = await api("widget", { dogID: dog.id, accountID });
  if (!settings.open) {
    await api("widget/revoke", { token, accountID });
    return "";
  }
  get("widget-secret").hidden = false;
  get("widget-value").value = JSON.stringify({ version: 1, origin: location.origin, token });
  return "Copy this code into the Pawalong script in Scriptable.";
}));
get("widget-revoke").addEventListener("click", () => widgetRequest(async (dog, accountID) => {
  if (!confirm("Remove access for all existing widgets for " + dog.pet.name + "?")) return "";
  await api("widget/revoke", { dogID: dog.id, accountID });
  get("widget-secret").hidden = true;
  get("widget-value").value = "";
  return "Widget access removed.";
}));

window.addEventListener("online", () => {
  scene.show(current()?.pet, true);
  if (adoption.open) refreshPreview();
  syncSoon(0);
});
window.addEventListener("offline", () => {
  if (state.linked) setStatus("Offline. Changes will sync when you reconnect.");
});
document.addEventListener("visibilitychange", () => {
  if (!document.hidden) syncSoon(0);
});
notices?.addEventListener("message", async () => {
  state = await transact();
  render();
});
setInterval(() => { if (!document.hidden) syncSoon(0); }, interval);

async function start() {
  render();
  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("/sw.js", { updateViaCache: "none" }).catch(() => {
      if (!state.linked) setStatus("Offline loading isn’t available yet.");
    });
  }
  state = await transact();
  stateLoaded = true;
  render();
  if (state.linked) {
    syncSoon(0);
  } else if (navigator.onLine && canRecoverAutomatically(state)) {
    // Recover if the browser committed the secure cookie but the page closed
    // before the matching IndexedDB save could finish.
    try {
      const snapshot = await api("sync", { ops: [] });
      if (!authInProgress) {
        await save((latest) => !canRecoverAutomatically(latest) ? latest :
          { ...mergeAccount(latest, snapshot), accountID: snapshot.accountID });
        syncSoon(0);
      }
    } catch { /* A visitor can play without a session. */ }
  }
}

start().catch(localError);
