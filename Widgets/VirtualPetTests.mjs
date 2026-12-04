import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {test} from "node:test";

const source = await readFile(new URL("./VirtualPet.js", import.meta.url), "utf8");
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;
const run = new AsyncFunction("FileManager", "Keychain", "Request", "ListWidget", "Font", "Color",
  "LinearGradient", "SFSymbol", "Size", "UUID", "Alert", "config", "Script", source);
const origin = "https://virtualpet.example";
const token = "vpw_" + "f".repeat(64);
const key = "virtualpet.widget.connection.v1";
const connection = {version: 1, origin, token, scope: "first-widget"};
const dog = {id: "dog-1", name: "Fern", breed: "border-collie", stage: 0,
  mood: "sleeping", updatedAt: 1_800_000_000_000};

class MockWidget {
  constructor() {
    this.labels = [];
    this.images = [];
  }
  addText(text) {
    this.labels.push(text);
    return {centerAlignText() {}};
  }
  addImage(image) {
    this.images.push(image);
    return {applyFittingContentMode() {}, centerAlignImage() {}};
  }
  addStack() { return this; }
  addSpacer() {}
  centerAlignContent() {}
  layoutVertically() {}
  setPadding() {}
}

class MockColor {
  static dynamic() { return "dynamic"; }
}

function environment(initialConnection = connection) {
  const keys = new Map(initialConnection ? [[key, JSON.stringify(initialConnection)]] : []);
  const files = new Map();
  const requests = [];
  const alerts = [];
  let response = {status: 200, data: dog};
  let widget;
  let completed = 0;
  let rejectedPortraits = [];
  const cache = {
    cacheDirectory: () => "/cache",
    joinPath: (base, name) => base + "/" + name,
    fileExists: (path) => files.has(path),
    createDirectory: (path) => files.set(path, null),
    remove: (path) => {
      for (const file of files.keys()) if (file === path || file.startsWith(path + "/")) files.delete(file);
    },
    readImage: (path) => files.get(path),
    readString: (path) => files.get(path),
    writeImage: (path, image) => files.set(path, image),
    writeString: (path, content) => files.set(path, content),
  };
  class MockRequest {
    constructor(url) { this.url = url; }
    async loadString() {
      requests.push(this);
      if (response.error) throw new Error("offline");
      this.response = {statusCode: response.status, mimeType: response.mimeType ?? "application/json"};
      return JSON.stringify(response.data);
    }
    async loadImage() {
      requests.push(this);
      if (rejectedPortraits.some(suffix => this.url.endsWith(suffix))) {
        this.response = {statusCode: 404};
        throw new Error("missing art");
      }
      this.response = {statusCode: 200};
      return {source: this.url};
    }
  }
  class MockAlert {
    addSecureTextField() {}
    addAction() {}
    addCancelAction() {}
    textFieldValue() { return this.constructor.contents; }
    async presentAlert() {
      alerts.push(this);
      return 0;
    }
  }
  const font = {
    mediumSystemFont: size => size,
    semiboldSystemFont: size => size,
  };
  const script = {setWidget: next => { widget = next; }, complete: () => { completed += 1; }};
  const parameters = [
    {local: () => cache}, {contains: key => keys.has(key), get: key => keys.get(key),
      set: (key, value) => keys.set(key, value), remove: key => keys.delete(key)},
    MockRequest, MockWidget, font, MockColor, class {}, {named: key => ({image: key})},
    class {}, {string: () => "new-widget-scope"}, MockAlert,
  ];
  return {
    keys, files, requests, alerts,
    setResponse: next => { response = next; },
    rejectPortraits: suffixes => { rejectedPortraits = suffixes; },
    async render(family = "small") {
      await run(...parameters, {runsInWidget: true, widgetFamily: family}, script);
      return widget;
    },
    async setUp(data) {
      MockAlert.contents = data;
      await run(...parameters, {runsInWidget: false}, script);
    },
    get completed() { return completed; },
  };
}

test("renders the chosen puppy and opens the app without exposing widget credentials", async () => {
  const mock = environment();
  const widget = await mock.render();
  assert.deepEqual(widget.labels, ["Fern", "Curled up asleep"]);
  assert.equal(widget.images[0].source, origin + "/widget/art/border-collie-puppy-sleep.png");
  assert.equal(widget.url, origin + "/");
  assert.equal(mock.requests[0].headers.Authorization, "Bearer " + token);
  assert.equal(mock.requests[0].onRedirect(), null);
  assert.equal(mock.requests[1].headers, undefined);
  assert.equal(mock.completed, 1);
  assert.ok([...mock.files.values()].every(value => typeof value !== "string" || !value.includes(token)));
});

test("falls back to regular artwork for puppies sharing adult assets and to cache offline", async () => {
  const mock = environment();
  mock.rejectPortraits(["yorkie-puppy-idle.png"]);
  mock.setResponse({status: 200, data: {...dog, breed: "yorkie", mood: "hungry"}});
  const first = await mock.render("medium");
  assert.equal(first.images[0].source, origin + "/widget/art/yorkie-idle.png");
  mock.setResponse({error: true});
  const second = await mock.render("accessoryRectangular");
  assert.deepEqual(second.labels, ["Fern", "Last seen hungry"]);
  assert.deepEqual(second.images, first.images);
});

test("displays every Lock Screen family, and never fetches inline artwork", async () => {
  const mock = environment();
  const inline = await mock.render("accessoryInline");
  assert.deepEqual(inline.labels, ["Fern · Asleep"]);
  assert.deepEqual(inline.images, []);
  assert.equal(mock.requests.length, 1);
  const circle = await mock.render("accessoryCircular");
  assert.deepEqual(circle.labels, ["Asleep"]);
  assert.equal(circle.images[0].source, origin + "/widget/art/border-collie-puppy-sleep.png");
});

test("clears cached dog and credentials after access ends", async () => {
  for (const status of [401, 404]) {
    const mock = environment();
    await mock.render();
    mock.setResponse({status});
    const widget = await mock.render();
    assert.deepEqual(widget.labels, ["Link ended"]);
    assert.equal(mock.keys.size, 0);
    assert.equal(mock.files.size, 0);
  }
});

test("retains the widget link and marks compact views stale when the site is unavailable", async () => {
  const mock = environment();
  await mock.render();
  mock.setResponse({status: 404, mimeType: "text/html"});
  assert.deepEqual((await mock.render("accessoryInline")).labels, ["Fern · Last seen asleep"]);
  mock.setResponse({status: 403});
  assert.deepEqual((await mock.render("accessoryCircular")).labels, ["Last seen"]);
  assert.ok(mock.keys.has(key));
});

test("reloads an unreadable cached portrait on the next online refresh", async () => {
  const mock = environment();
  await mock.render();
  mock.files.set("/cache/VirtualPetWidget/portrait.png", null);
  const widget = await mock.render();
  assert.equal(widget.images[0].source, origin + "/widget/art/border-collie-puppy-sleep.png");
  assert.equal(mock.requests.length, 4);
});

test("does not show another account’s snapshot after a link changes", async () => {
  const mock = environment();
  await mock.render();
  mock.keys.set(key, JSON.stringify({...connection, scope: "different-link"}));
  mock.setResponse({error: true});
  const widget = await mock.render();
  assert.deepEqual(widget.labels, ["Dog unavailable"]);
  assert.deepEqual(widget.images, []);
});

test("requires valid HTTPS setup, verifies read-only access, and stores only in Keychain", async () => {
  const mock = environment(null);
  assert.deepEqual((await mock.render()).labels, ["Open Scriptable to set up"]);
  assert.equal(mock.requests.length, 0);
  await mock.setUp(JSON.stringify({...connection, origin: "http://virtualpet.example"}));
  assert.equal(mock.alerts.at(-1).title, "Code unreadable");
  assert.equal(mock.requests.length, 0);
  await mock.setUp(JSON.stringify({version: 1, origin, token}));
  assert.equal(mock.alerts.at(-1).title, "Widget linked");
  assert.deepEqual(JSON.parse(mock.keys.get(key)), {...connection, scope: "new-widget-scope"});
  assert.ok([...mock.files.values()].every(value => typeof value !== "string" || !value.includes(token)));
  mock.setResponse({error: true});
  assert.deepEqual((await mock.render()).labels, ["Fern", "Last seen asleep"]);
});
