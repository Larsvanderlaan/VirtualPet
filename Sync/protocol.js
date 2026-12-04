export const maxBytes = 512 * 1024;
export const swiftDateOffset = 978307200;

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const unsafeKeys = new Set(["__proto__", "constructor", "prototype", "password", "token", "relayToken", "recoveryCode"]);
const requiredFields = ["name", "lastMeal", "traits", "coat", "experience", "practice", "processed", "quiet"];
const lastMealFields = new Set(["lastMeal", "lastGrowthMeal", "catLastMeal", "catLastGrowthMeal"]);
const counters = new Set(["experience", "catExperience"]);
const sets = new Set(["processed", "collectedTricks"]);
const optionalBooleans = new Set([
    "windowPerches", "needsBreedChoice", "hideBedtimePet", "allowCatOutings",
    "wearsSweater", "wearsHat", "barkSounds", "spontaneousCursorChase"
]);
const optionalStrings = new Set(["chosenBreed", "specialtyTrick", "chosenBed", "chosenBedColor", "chosenOutfitColor"]);
const looks = new Set(["classic", "boy", "girl"]);
const genders = new Set(["boy", "girl"]);
const incrementableMaps = {
    traits: { max: 1, keys: new Set(["social", "curious", "playful"]) },
    trustByKind: { max: 1, keys: new Set(["dog", "cat"]) },
    practice: { max: 3 },
    habits: { max: 12 }
};

export class SyncError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

function check(test, message = "This sync change is invalid.") {
    if (!test) throw new SyncError(400, message);
}

function object(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function normalizeID(value) {
    check(typeof value === "string" && uuidPattern.test(value), "This dog or change ID is invalid.");
    return value.toLowerCase();
}

function integer(value, max = Number.MAX_SAFE_INTEGER) {
    return Number.isSafeInteger(value) && value >= 0 && value <= max;
}

function score(value) {
    return Number.isFinite(value) && value >= 0 && value <= 1;
}

function shortString(value, max = 128) {
    return typeof value === "string" && value.length <= max && !/[\p{Cc}\p{Zl}\p{Zp}]/u.test(value);
}

function jsonValue(value, depth = 0) {
    if (depth > 12) return false;
    if (value === null || typeof value === "boolean") return true;
    if (typeof value === "number") return Number.isFinite(value);
    if (typeof value === "string") return value.length <= 4096;
    if (Array.isArray(value)) return value.length <= 5000 && value.every(item => jsonValue(item, depth + 1));
    return object(value) && Object.keys(value).length <= 3000 && Object.entries(value).every(([key, item]) =>
        shortString(key) && !unsafeKeys.has(key) && jsonValue(item, depth + 1));
}

function traits(value) {
    return object(value) && [value.social, value.curious, value.playful].every(score);
}

function stringSet(value) {
    return Array.isArray(value) && value.every(member => shortString(member));
}

function petField(key, value) {
    if (value === null) return !requiredFields.includes(key);
    if (key === "name") return typeof value === "string" && value.trim().length > 0 && shortString(value, 56) && [...value].length <= 28;
    if (lastMealFields.has(key) || key === "adoptedAt") return Number.isFinite(value);
    if (key === "traits" || key === "startingTraits") return traits(value);
    if (key === "coat") return integer(value, 3);
    if (counters.has(key) || key === "experienceBeforeReset") return integer(value);
    if (key === "quiet" || optionalBooleans.has(key)) return typeof value === "boolean";
    if (key === "perch") return score(value);
    if (sets.has(key)) return stringSet(value);
    if (key === "practice") return object(value) && Object.values(value).every(level => integer(level, 3));
    if (key === "habits") return object(value) && Object.values(value).every(level => integer(level, 12));
    if (key === "trustByKind") return object(value) && Object.values(value).every(score);
    if (key === "display") return integer(value, 0xffffffff);
    if (key === "dogGender") return genders.has(value);
    if (key === "chosenDogLook") return looks.has(value);
    if (key === "selectedKind") return value === "dog" || value === "cat";
    if (optionalStrings.has(key)) return shortString(value);
    return true;
}

function petFields(value, complete = false) {
    check(object(value) && jsonValue(value), "This dog contains invalid data.");
    check(!complete || requiredFields.every(key => Object.hasOwn(value, key)), "This dog is missing required fields.");
    check(Object.entries(value).every(([key, item]) => petField(key, item)), "This dog has an invalid name, care state or appearance.");
}

function validMemories(value) {
    return Array.isArray(value) && value.length <= 100 && value.every(memory => object(memory) &&
        [memory.id, memory.homeID, memory.guestID].every(id => typeof id === "string" && uuidPattern.test(id)) &&
        Number.isFinite(memory.date));
}

function validProfile(value) {
    check(object(value) && jsonValue(value), "This household profile is invalid.");
    for (const [key, data] of Object.entries(value)) {
        if (key === "ownerName") check(data === null || shortString(data, 80));
        else if (key === "memories") check(data === null || validMemories(data));
        else if (key === "localFriendships") check(data === null || object(data));
        else throw new SyncError(400, "This household profile field is unsupported.");
    }
}

function validMapIncrements(value) {
    return object(value) && Object.entries(value).every(([field, map]) => {
        if (!Object.hasOwn(incrementableMaps, field) || !object(map) || Object.keys(map).length > 64) return false;
        const { max, keys } = incrementableMaps[field];
        return Object.entries(map).every(([key, delta]) => {
            if (keys) return keys.has(key) && Number.isFinite(delta) && Math.abs(delta) <= max;
            return shortString(key, 64) && !unsafeKeys.has(key) && integer(delta, max);
        });
    });
}

export function readOps(body) {
    check(object(body) && Array.isArray(body.ops) && body.ops.length <= 64, "Send up to 64 changes at once.");
    return body.ops.map(operation => {
        check(object(operation));
        const id = normalizeID(operation.id);
        const { kind, pet, set = {}, inc = {}, union = {}, mapInc = {}, at } = operation;
        if (kind === "profile") {
            validProfile(set);
            check(object(union) && Object.keys(union).every(key => key === "memories") && jsonValue(union));
            if (Object.hasOwn(union, "memories")) check(validMemories(union.memories));
            return { id, kind, set, union };
        }
        const dogID = normalizeID(operation.dogID);
        if (kind === "create") {
            petFields(pet, true);
            return { id, kind, dogID, pet };
        }
        if (kind === "delete") return { id, kind, dogID };
        if (kind === "feed") {
            check(Number.isFinite(at), "This meal needs a valid date.");
            return { id, kind, dogID, at };
        }
        check(kind === "change", "This dog change is unsupported.");
        petFields(set);
        check(object(inc) && Object.entries(inc).every(([key, item]) => counters.has(key) && integer(item, 1_000_000)));
        check(object(union) && jsonValue(union) && Object.entries(union).every(([key, item]) => sets.has(key) && stringSet(item)));
        check(validMapIncrements(mapInc));
        return { id, kind, dogID, set, inc, union, mapInc };
    });
}

function changePet(pet, op) {
    for (const [key, value] of Object.entries(op.set)) {
        pet[key] = lastMealFields.has(key) && typeof pet[key] === "number" && typeof value === "number"
            ? Math.max(pet[key], value) : value;
    }
    for (const [key, increment] of Object.entries(op.inc)) {
        pet[key] = Math.min(Number.MAX_SAFE_INTEGER, (pet[key] ?? 0) + increment);
    }
    for (const [key, members] of Object.entries(op.union)) {
        pet[key] = [...new Set([...(pet[key] ?? []), ...members])];
    }
    for (const [field, increments] of Object.entries(op.mapInc)) {
        const values = { ...pet[field] };
        const { max } = incrementableMaps[field];
        for (const [key, delta] of Object.entries(increments)) {
            const fallback = field === "trustByKind" ? (key === "dog" ? 0.42 : 0.18) : 0;
            values[key] = Math.min(max, Math.max(0, (values[key] ?? fallback) + delta));
        }
        pet[field] = values;
    }
}

function feed(pet, date, now) {
    // Swift encodes Date as seconds since 2001. Allow short clock skew while bounding future meals.
    const at = Math.min(date, now / 1000 - swiftDateOffset + 300);
    pet.lastMeal = Math.max(pet.lastMeal, at);
    if (pet.lastGrowthMeal != null && at - pet.lastGrowthMeal < 3 * 3600) return;
    pet.lastGrowthMeal = at;
    pet.experience = Math.min(Number.MAX_SAFE_INTEGER, pet.experience + 1);
    pet.trustByKind = { ...pet.trustByKind, dog: Math.min(1, (pet.trustByKind?.dog ?? 0.42) + 0.08) };
    pet.traits = { ...pet.traits, social: pet.traits.social + 0.045 * (0.67 - pet.traits.social) };
}

function mergeMemories(profile, members) {
    const keyed = new Map((profile.memories ?? []).map(memory => [memory.id.toLowerCase(), memory]));
    for (const memory of members) {
        const id = memory.id.toLowerCase();
        if (!keyed.has(id)) keyed.set(id, memory);
    }
    profile.memories = [...keyed.values()].sort((first, second) => second.date - first.date).slice(0, 100);
}

function pruneProfile(state) {
    const { profile, deleted } = state;
    if (profile.memories) {
        profile.memories = profile.memories.filter(memory => !deleted[memory.homeID.toLowerCase()] && !deleted[memory.guestID.toLowerCase()]);
    }
    if (profile.localFriendships) {
        profile.localFriendships = Object.fromEntries(Object.entries(profile.localFriendships)
            .filter(([id]) => id.split("/").every(member => !deleted[member.toLowerCase()])));
    }
}

export function applyOps(state, ops, now) {
    let profileNeedsPruning = false;
    for (const op of ops) {
        if (op.kind === "profile") {
            Object.assign(state.profile, op.set);
            if (op.union.memories) mergeMemories(state.profile, op.union.memories);
            profileNeedsPruning = true;
            continue;
        }
        const id = op.dogID;
        const dog = state.dogs[id];
        if (op.kind === "delete") {
            delete state.dogs[id];
            state.deleted[id] = true;
            profileNeedsPruning = true;
        } else if (op.kind === "create" && !dog && !state.deleted[id]) {
            state.dogs[id] = { pet: { ...op.pet }, updatedAt: now };
        } else if (dog && (op.kind === "change" || op.kind === "feed")) {
            if (op.kind === "change") changePet(dog.pet, op);
            else feed(dog.pet, op.at, now);
            dog.updatedAt = now;
        }
    }
    if (profileNeedsPruning) pruneProfile(state);
}

export function widgetSnapshot(id, dog, now) {
    const { pet, updatedAt } = dog;
    const age = pet.experience >= 12 ? 2 : pet.experience >= 5 ? 1 : 0;
    const hungry = now / 1000 - swiftDateOffset - pet.lastMeal > 6 * 3600;
    return {
        id, name: pet.name, breed: pet.chosenBreed ?? "yorkie", stage: age,
        mood: pet.quiet ? "sleeping" : hungry ? "hungry" : "happy", updatedAt,
        look: pet.chosenDogLook ?? pet.dogGender ?? "classic", coat: pet.coat, gender: pet.dogGender ?? undefined,
        outfit: {
            sweater: pet.wearsSweater === true, hat: pet.wearsHat === true,
            color: pet.chosenOutfitColor ?? undefined
        }
    };
}
