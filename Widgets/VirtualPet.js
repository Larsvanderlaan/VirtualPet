// Run in the free Scriptable app. This widget only reads your selected dog.
const connectionKey = "virtualpet.widget.connection.v1";
const cache = FileManager.local();
const cacheDirectory = cache.joinPath(cache.cacheDirectory(), "VirtualPetWidget");
const snapshotPath = cache.joinPath(cacheDirectory, "snapshot.json");
const portraitPath = cache.joinPath(cacheDirectory, "portrait.png");
const portraitKeyPath = cache.joinPath(cacheDirectory, "portrait-key");
const originPattern = /^https:\/\/([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?::([0-9]{1,5}))?$/i;
const tokenPattern = /^vpw_[0-9a-f]{64}$/;
const moodLabels = {happy: "Happy to see you", hungry: "Ready for a meal", sleeping: "Curled up asleep"};
const shortMoodLabels = {happy: "Happy", hungry: "Hungry", sleeping: "Asleep"};

function parseConnection(text) {
  const data = JSON.parse(text);
  const origin = typeof data?.origin === "string" && data.origin.length <= 261 ? data.origin.match(originPattern) : null;
  if (data?.version !== 1 || !origin || (origin[2] !== undefined && (Number(origin[2]) < 1 || Number(origin[2]) > 65535)) ||
      typeof data.token !== "string" || !tokenPattern.test(data.token)) {
    throw new Error("Copy a new setup code from Pawalong and try again.");
  }
  return {version: 1, origin: data.origin, token: data.token};
}

function readConnection() {
  if (!Keychain.contains(connectionKey)) return null;
  try {
    const saved = JSON.parse(Keychain.get(connectionKey));
    if (typeof saved.scope !== "string") return null;
    return {...parseConnection(JSON.stringify(saved)), scope: saved.scope};
  } catch {
    return null;
  }
}

function cleanSnapshot(data) {
  if (!data || typeof data.id !== "string" || typeof data.name !== "string" ||
      !data.name.trim() || Array.from(data.name).length > 28 ||
      typeof data.breed !== "string" || !/^[a-z][a-z0-9-]{0,35}$/.test(data.breed) ||
      ![0, 1, 2].includes(data.stage) || !Object.hasOwn(moodLabels, data.mood) ||
      !Number.isFinite(data.updatedAt) || data.updatedAt <= 0) {
    throw new Error("Pawalong returned incomplete widget data.");
  }
  const name = data.name.replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]/g, "").trim();
  if (!name) throw new Error("Pawalong returned an empty dog name.");
  return {id: data.id, name, breed: data.breed, stage: data.stage, mood: data.mood,
    updatedAt: data.updatedAt};
}

function ensureCache() {
  if (!cache.fileExists(cacheDirectory)) cache.createDirectory(cacheDirectory, true);
}

function clearCache() {
  try {
    if (cache.fileExists(cacheDirectory)) cache.remove(cacheDirectory);
  } catch {
    // Cached results are also scoped to the saved connection.
  }
}

function cachedDog(connection) {
  try {
    if (!cache.fileExists(snapshotPath)) return null;
    const stored = JSON.parse(cache.readString(snapshotPath));
    return stored.scope === connection.scope ? cleanSnapshot(stored.dog) : null;
  } catch {
    return null;
  }
}

function rememberDog(connection, dog) {
  try {
    ensureCache();
    cache.writeString(snapshotPath, JSON.stringify({scope: connection.scope, dog}));
  } catch {
    // A fresh result can still be displayed if the cache is unavailable.
  }
}

function makeRequest(url) {
  const request = new Request(url);
  request.timeoutInterval = 7;
  // A redirect must not carry the read-only credential to another host.
  request.onRedirect = () => null;
  return request;
}

async function fetchDog(connection) {
  const request = makeRequest(connection.origin + "/api/widget");
  request.headers = {Authorization: "Bearer " + connection.token, Accept: "application/json"};
  let body;
  try {
    body = await request.loadString();
  } catch {
    // Some Scriptable versions throw for non-success HTTP responses.
  }
  const status = request.response?.statusCode;
  const mimeType = request.response?.mimeType?.split(";")[0].trim().toLowerCase();
  if (mimeType === "application/json" && [401, 404].includes(status)) return {kind: "ended"};
  if (status !== 200 || !body) return {kind: "unavailable"};
  try {
    return {kind: "ready", dog: cleanSnapshot(JSON.parse(body))};
  } catch {
    return {kind: "unavailable"};
  }
}

function portraitCandidates(dog) {
  const preferred = dog.stage === 0 ? [dog.breed + "-puppy", dog.breed] : [dog.breed];
  const pose = dog.mood === "sleeping" ? "sleep" : "idle";
  return preferred.map(variant => "/widget/art/" + variant + "-" + pose + ".png");
}

function portraitCacheKey(connection, dog) {
  return [connection.scope, dog.id, dog.breed, dog.stage, dog.mood === "sleeping" ? "sleep" : "idle"].join("|");
}

async function dogPortrait(connection, dog, allowNetwork) {
  const imageKey = portraitCacheKey(connection, dog);
  try {
    if (cache.fileExists(portraitKeyPath) && cache.readString(portraitKeyPath) === imageKey &&
        cache.fileExists(portraitPath)) {
      const portrait = cache.readImage(portraitPath);
      if (portrait) return portrait;
    }
  } catch {
    // A partially written cache must not prevent the next refresh.
  }
  if (!allowNetwork) return null;
  for (const path of portraitCandidates(dog)) {
    const request = makeRequest(connection.origin + path);
    try {
      const portrait = await request.loadImage();
      if (request.response?.statusCode !== 200 || !portrait) continue;
      try {
        ensureCache();
        if (cache.fileExists(portraitKeyPath)) cache.remove(portraitKeyPath);
        cache.writeImage(portraitPath, portrait);
        cache.writeString(portraitKeyPath, imageKey);
      } catch {
        // Show the fetched portrait when the system cache is full.
      }
      return portrait;
    } catch {
      // Some breeds use the same base artwork for all ages.
    }
  }
  return null;
}

async function viewState(connection, {usePortrait = true} = {}) {
  if (!connection) return {kind: "unlinked"};
  const live = await fetchDog(connection);
  if (live.kind === "ended") {
    if (readConnection()?.scope === connection.scope) {
      clearCache();
      Keychain.remove(connectionKey);
    }
    return live;
  }
  const online = live.kind === "ready";
  const dog = online ? live.dog : cachedDog(connection);
  if (!dog) return {kind: "unavailable"};
  if (online) rememberDog(connection, dog);
  const portrait = usePortrait ? await dogPortrait(connection, dog, online) : null;
  return {kind: online ? "ready" : "cached", dog, portrait};
}

function widgetLabel(container, value, font, color) {
  const text = container.addText(value);
  text.font = font;
  text.lineLimit = 1;
  text.minimumScaleFactor = 0.7;
  if (color) text.textColor = color;
  return text;
}

function addPortrait(container, image, width, height) {
  const art = container.addImage(image || SFSymbol.named("pawprint.fill").image);
  art.imageSize = new Size(width, height);
  art.applyFittingContentMode();
  art.centerAlignImage();
}

function renderWidget(state, family, origin) {
  const widget = new ListWidget();
  const accessory = family.startsWith("accessory");
  if (origin) widget.url = origin + "/";
  widget.refreshAfterDate = new Date(Date.now() + 30 * 60 * 1000);
  if (!accessory) {
    const gradient = new LinearGradient();
    gradient.colors = [
      Color.dynamic(new Color("#fff5e5"), new Color("#322522")),
      Color.dynamic(new Color("#f4d5b9"), new Color("#51342c")),
    ];
    gradient.locations = [0, 1];
    widget.backgroundGradient = gradient;
    widget.setPadding(12, 12, 12, 12);
  }
  const ink = accessory ? null : Color.dynamic(new Color("#322422"), new Color("#fff5e5"));
  const muted = accessory ? null : Color.dynamic(new Color("#684335"), new Color("#f2cfb0"));
  if (!state.dog) {
    const status = {ended: "Link ended", unlinked: "Open Scriptable to set up", unavailable: "Dog unavailable"};
    widgetLabel(widget, family === "accessoryCircular" ? "Set up" : status[state.kind], Font.semiboldSystemFont(12), ink);
    return widget;
  }
  const {dog, portrait} = state;
  const cached = state.kind === "cached";
  const shortMood = shortMoodLabels[dog.mood];
  const mood = cached ? "Last seen " + shortMood.toLowerCase() : moodLabels[dog.mood];
  if (family === "accessoryInline") {
    widgetLabel(widget, dog.name + " · " + (cached ? mood : shortMood), Font.semiboldSystemFont(12));
  } else if (family === "accessoryCircular") {
    widget.addSpacer();
    const art = widget.addStack();
    art.addSpacer();
    addPortrait(art, portrait, 42, 32);
    art.addSpacer();
    widgetLabel(widget, cached ? "Last seen" : shortMood, Font.semiboldSystemFont(9)).centerAlignText();
    widget.addSpacer();
  } else if (family === "accessoryRectangular" || family === "medium") {
    const row = widget.addStack();
    row.centerAlignContent();
    row.spacing = 6;
    const width = accessory ? 39 : 90;
    addPortrait(row, portrait, width, accessory ? 35 : 83);
    const labels = row.addStack();
    labels.layoutVertically();
    widgetLabel(labels, dog.name, Font.semiboldSystemFont(accessory ? 13 : 23), ink);
    widgetLabel(labels, mood, Font.mediumSystemFont(accessory ? 10 : 12), muted);
  } else {
    widgetLabel(widget, dog.name, Font.semiboldSystemFont(17), ink);
    widget.addSpacer();
    addPortrait(widget, portrait, 105, 69);
    widget.addSpacer();
    widgetLabel(widget, mood, Font.mediumSystemFont(11), muted);
  }
  return widget;
}

async function showAlert(title, message) {
  const alert = new Alert();
  alert.title = title;
  alert.message = message;
  alert.addAction("OK");
  await alert.presentAlert();
}

async function setUpWidget() {
  const alert = new Alert();
  alert.title = "Link your dog";
  alert.message = "In Pawalong, open widget setup and copy the setup code for your dog. Paste it below.";
  alert.addSecureTextField("Widget setup code");
  alert.addAction("Link");
  alert.addCancelAction("Cancel");
  if (await alert.presentAlert() !== 0) return;
  let connection;
  try {
    connection = parseConnection(alert.textFieldValue(0));
  } catch {
    await showAlert("Code unreadable", "Copy a new setup code from Pawalong and try again.");
    return;
  }
  const result = await fetchDog(connection);
  if (result.kind !== "ready") {
    const message = result.kind === "ended" ?
      "Make a new setup code in Pawalong and try again." :
      "Check your connection, then try the setup code again.";
    await showAlert("Couldn’t link the widget", message);
    return;
  }
  clearCache();
  const linked = {...connection, scope: UUID.string()};
  Keychain.set(connectionKey, JSON.stringify(linked));
  rememberDog(linked, result.dog);
  await showAlert("Widget linked", "Add a Scriptable widget and choose the Pawalong script.");
}

async function runVirtualPetWidget() {
  const connection = readConnection();
  if (config.runsInWidget || config.runsInAccessoryWidget) {
    const family = config.widgetFamily || "small";
    const state = await viewState(connection, {usePortrait: family !== "accessoryInline"});
    Script.setWidget(renderWidget(state, family, connection?.origin));
  } else if (!connection) {
    await setUpWidget();
  } else {
    const actions = new Alert();
    actions.title = "Pawalong widget";
    actions.addAction("Preview");
    actions.addAction("Link another dog");
    actions.addDestructiveAction("Clear link on this iPhone");
    actions.addCancelAction("Cancel");
    const choice = await actions.presentAlert();
    if (choice === 0) {
      const state = await viewState(connection);
      await renderWidget(state, "small", connection.origin).presentSmall();
    }
    if (choice === 1) await setUpWidget();
    if (choice === 2) {
      clearCache();
      Keychain.remove(connectionKey);
    }
  }
  Script.complete();
}

await runVirtualPetWidget();
