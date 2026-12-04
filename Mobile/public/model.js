export const referenceEpoch = 978307200;
export const growthInterval = 3 * 60 * 60;
export const defaultBreed = "yorkie";

export const breeds = {
  "australian-shepherd": ["Australian Shepherd", 1.00, 7],
  "blue-heeler-mix": ["Blue Heeler Mix", 1.00, 7.5],
  "border-collie": ["Border Collie", 1.01, 8],
  borzoi: ["Borzoi", 1.12, 7],
  boxer: ["Boxer", 1, 8],
  corgi: ["Corgi", .91, 4],
  dachshund: ["Dachshund", .96, 6],
  "golden-retriever": ["Golden Retriever", 1.04, 7],
  "great-dane": ["Great Dane", 1.09, 9],
  "italian-greyhound": ["Italian Greyhound", 1.01, 9],
  lab: ["Labrador", 1.03, 7],
  mastiff: ["Mastiff", 1.16, 6],
  mixed: ["Mixed Breed", .97, 6],
  pug: ["Pug", .88, 5],
  sheepdog: ["Sheepdog", 1.04, 6],
  yorkie: ["Yorkie", .87, 5],
};

export function now() {
  return Date.now() / 1000 - referenceEpoch;
}

export function breedOf(pet) {
  const name = pet.chosenBreed;
  return Object.hasOwn(breeds, name) ? name : defaultBreed;
}

export function stageOf(pet) {
  return pet.experience >= 12 ? 2 : pet.experience >= 5 ? 1 : 0;
}

export function newPet(name, breed, gender, at = now()) {
  const traits = Object.fromEntries(["social", "curious", "playful"]
    .map((key) => [key, .36 + .35 * Math.random()]));
  return {
    name,
    chosenBreed: breed,
    dogGender: gender,
    adoptedAt: at,
    lastMeal: at - growthInterval,
    traits,
    startingTraits: traits,
    coat: Math.floor(Math.random() * 4),
    experience: 0,
    practice: {},
    processed: [],
    quiet: false,
  };
}

export function initialState() {
  return { dogs: [], profile: {}, active: null, linked: false, outbox: [] };
}

export function canRecoverAutomatically(state) {
  return !state.linked && !state.automaticRecoveryBlocked;
}

export function disconnectAccount(state) {
  return {
    ...state, linked: false, accountID: undefined, revision: undefined,
    detachedAccountID: state.accountID ?? state.detachedAccountID,
    detachedDogIDs: state.accountID ? state.dogs.map((dog) => dog.id) : state.detachedDogIDs,
    automaticRecoveryBlocked: true, outbox: [],
  };
}

export function activate(state, dogID) {
  return { ...state, active: state.dogs.some((dog) => dog.id === dogID) ? dogID : state.dogs[0]?.id ?? null };
}

function applyFeed(pet, at) {
  let updated = { ...pet, lastMeal: Math.max(pet.lastMeal, at) };
  if (pet.lastGrowthMeal == null || at - pet.lastGrowthMeal >= growthInterval) {
    updated = {
      ...updated,
      lastGrowthMeal: at,
      experience: pet.experience + 1,
      traits: { ...pet.traits, social: pet.traits.social + .045 * (.67 - pet.traits.social) },
      trustByKind: { ...pet.trustByKind, dog: Math.min(1, (pet.trustByKind?.dog ?? .42) + .08) },
    };
  }
  return updated;
}

function changed(pet, op) {
  const updated = { ...pet, ...op.set };
  for (const [key, value] of Object.entries(op.inc ?? {})) {
    updated[key] = (updated[key] ?? 0) + value;
  }
  for (const [key, values] of Object.entries(op.union ?? {})) {
    updated[key] = [...new Set([...(updated[key] ?? []), ...values])];
  }
  return updated;
}

export function project(document, operations) {
  const state = {
    dogs: new Map(document.dogs.map((dog) => [dog.id, dog.pet])),
    profile: { ...document.profile },
  };
  for (const op of operations) {
    const pet = state.dogs.get(op.dogID);
    switch (op.kind) {
      case "create":
        if (!pet) state.dogs.set(op.dogID, op.pet);
        break;
      case "delete":
        state.dogs.delete(op.dogID);
        break;
      case "change":
        if (pet) state.dogs.set(op.dogID, changed(pet, op));
        break;
      case "feed":
        if (pet) state.dogs.set(op.dogID, applyFeed(pet, op.at));
        break;
      case "profile":
        Object.assign(state.profile, op.set);
        if (op.union?.memories) {
          const memories = new Map((state.profile.memories ?? []).map((memory) => [memory.id.toLowerCase(), memory]));
          for (const memory of op.union.memories) {
            const id = memory.id.toLowerCase();
            if (!memories.has(id)) memories.set(id, memory);
          }
          state.profile.memories = Array.from(memories.values())
            .sort((first, second) => second.date - first.date).slice(0, 100);
        }
        break;
    }
  }
  return { dogs: Array.from(state.dogs, ([id, pet]) => ({ id, pet })), profile: state.profile };
}

export function append(state, op) {
  return activate({
    ...state,
    ...project(state, [op]),
    outbox: state.linked ? [...state.outbox, op] : state.outbox,
  }, state.active ?? op.dogID);
}

export function confirmSync(state, snapshot, submitted) {
  if (Number.isInteger(state.revision) &&
      (!Number.isInteger(snapshot.revision) || snapshot.revision < state.revision)) return state;
  const accepted = new Set(submitted.map((op) => op.id));
  const outbox = state.outbox.filter((op) => !accepted.has(op.id));
  return activate({ ...state, ...project(snapshot, outbox), revision: snapshot.revision ?? state.revision, outbox }, state.active);
}

function compareContent(value) {
  return JSON.stringify(value, (_key, item) =>
    item && typeof item === "object" && !Array.isArray(item) ?
      Object.fromEntries(Object.keys(item).sort().map((key) => [key, item[key]])) : item);
}

function compareDog(pet) {
  const fields = { ...pet };
  for (const key of ["processed", "collectedTricks"]) {
    if (Array.isArray(fields[key])) fields[key] = [...fields[key]].sort();
  }
  return compareContent(fields);
}

function checkDetachedRelink(state, snapshot) {
  if (!state.detachedAccountID || state.detachedAccountID !== snapshot.accountID) return;
  const cloudDogs = new Map(snapshot.dogs.map((dog) => [dog.id, dog.pet]));
  const detachedDogs = new Set(state.detachedDogIDs);
  const cloudMemories = new Map((snapshot.profile.memories ?? []).map((memory) => [memory.id.toLowerCase(), memory]));
  const changedDogs = state.dogs.some(({ id, pet }) => cloudDogs.has(id) ?
    compareDog(pet) !== compareDog(cloudDogs.get(id)) : detachedDogs.has(id));
  const changedHistory = (state.profile.memories ?? []).some((memory) =>
    compareContent(memory) !== compareContent(cloudMemories.get(memory.id.toLowerCase())));
  if (changedDogs || changedHistory) {
    throw new Error("The dogs or history in this account differ from the copies on this iPhone. Your local copies are safe. Create a separate sync account to keep these copies online.");
  }
}

export function mergeAccount(state, snapshot, id = () => crypto.randomUUID()) {
  checkDetachedRelink(state, snapshot);
  const remoteIDs = new Set(snapshot.dogs.map((dog) => dog.id));
  const pendingCreations = new Set(state.outbox.filter((op) => op.kind === "create").map((op) => op.dogID));
  const uploads = state.dogs.filter((dog) => !remoteIDs.has(dog.id) && !pendingCreations.has(dog.id))
    .map((dog) => ({ id: id(), kind: "create", dogID: dog.id, pet: dog.pet }));
  const remoteMemoryIDs = new Set((snapshot.profile.memories ?? []).map((memory) => memory.id.toLowerCase()));
  const memories = (state.profile.memories ?? []).filter((memory) => !remoteMemoryIDs.has(memory.id.toLowerCase()));
  const uploadHistory = memories.length ? [{ id: id(), kind: "profile", union: { memories } }] : [];
  const outbox = [...uploads, ...uploadHistory, ...state.outbox];
  // A fresh device opens an existing cloud dog first, while retaining any offline dogs.
  const active = snapshot.dogs.length && !remoteIDs.has(state.active) ? snapshot.dogs[0].id : state.active;
  return activate({
    ...state, ...project(snapshot, outbox), linked: true, revision: snapshot.revision,
    detachedAccountID: undefined, detachedDogIDs: undefined, automaticRecoveryBlocked: false, outbox,
  }, active);
}

const databaseName = "virtualpet-mobile";
let connection;

function database() {
  if (!connection) {
    connection = new Promise((resolve, reject) => {
      const request = indexedDB.open(databaseName, 1);
      request.onupgradeneeded = () => request.result.createObjectStore("game");
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }
  return connection;
}

// Each window commits against the latest state. A background fetch cannot
// discard actions added by a different window while its request was in flight.
export async function transact(update = (state) => state) {
  const db = await database();
  return new Promise((resolve, reject) => {
    const tx = db.transaction("game", "readwrite");
    const store = tx.objectStore("game");
    const request = store.get("state");
    let next;
    let failure;
    request.onsuccess = () => {
      try {
        next = update(request.result ?? initialState());
        store.put(next, "state");
      } catch (error) {
        failure = error;
        tx.abort();
      }
    };
    tx.oncomplete = () => resolve(next);
    tx.onabort = () => reject(failure ?? tx.error);
  });
}
