import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import path from "node:path"

const controllerPath = path.resolve(
  "app/javascript/recording_studio_publishable/controllers/publishable_hydrate_controller.js"
)
const source = readFileSync(controllerPath, "utf8").replace(
  'import { Controller } from "@hotwired/stimulus"',
  "class Controller {}"
)
const wrapped = [
  "const document = {",
  "  get cookie() { return globalThis.document.cookie },",
  "  set cookie(value) { globalThis.document.cookie = value },",
  "  querySelector(...args) { return globalThis.document.querySelector(...args) },",
  "  querySelectorAll(...args) { return globalThis.document.querySelectorAll(...args) },",
  "  createElement(...args) { return globalThis.document.createElement(...args) },",
  "  get head() { return globalThis.document.head }",
  "}",
  "const window = { get location() { return globalThis.window.location } }",
  "const fetch = (...args) => globalThis.fetch(...args)",
  source
].join("\n")
const { default: HydrateController } = await import(
  `data:text/javascript,${encodeURIComponent(wrapped)}`
)

function installDom({ cookie = "", origin = false } = {}) {
  const metas = []
  const slots = {
    account_nav: { innerHTML: "Guest" }
  }
  const assigned = []

  globalThis.document = {
    cookie,
    querySelector(selector) {
      const match = selector.match(/^meta\[name="([^"]+)"\]$/)
      if (!match) return null
      return metas.find((meta) => meta.name === match[1]) || null
    },
    querySelectorAll(selector) {
      const match = selector.match(/^\[data-publishable-hydrate-slot="([^"]+)"\]$/)
      if (!match) return []
      const slot = slots[match[1]]
      return slot ? [slot] : []
    },
    createElement() {
      const meta = {
        name: "",
        content: "",
        setAttribute(name, value) {
          this[name] = value
        }
      }
      return meta
    },
    head: {
      appendChild(meta) {
        metas.push(meta)
      }
    }
  }

  const href = origin
    ? "https://example.test/published/abc/story?_origin=1"
    : "https://example.test/published/abc/story"
  globalThis.window = {
    location: {
      href,
      assign(url) {
        assigned.push(url)
      }
    }
  }
  globalThis.URL = URL

  return { metas, slots, assigned }
}

function buildController() {
  const controller = new HydrateController()
  controller.urlValue = "https://example.test/publishable_viewer/abc"
  controller.hintCookieValue = "rs_signed_in"
  return controller
}

async function withFetch(handler, run) {
  const calls = []
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options })
    return handler(url, options)
  }
  await run(calls)
  return calls
}

{
  installDom({ cookie: "" })
  const calls = await withFetch(async () => {
    throw new Error("anonymous visitors must not fetch")
  }, async () => {
    await buildController().connect()
  })
  assert.equal(calls.length, 0)
}

{
  const dom = installDom({ cookie: "rs_signed_in=1" })
  const calls = await withFetch(async () => ({
    ok: true,
    json: async () => ({
      signed_in: false,
      csrf_token: null,
      reload_origin: false,
      fragments: {}
    })
  }), async () => {
    await buildController().connect()
  })
  assert.equal(calls.length, 1)
  assert.equal(calls[0].options.credentials, "same-origin")
  assert.equal(calls[0].options.headers.Accept, "application/json")
  assert.match(globalThis.document.cookie, /rs_signed_in=; Max-Age=0; path=\//)
  assert.equal(dom.slots.account_nav.innerHTML, "Guest")
}

{
  const dom = installDom({ cookie: "rs_signed_in=1" })
  await withFetch(async () => ({
    ok: true,
    json: async () => ({
      signed_in: true,
      csrf_token: "tok-123",
      reload_origin: true,
      fragments: { account_nav: "<nav>Account</nav>" }
    })
  }), async () => {
    await buildController().connect()
  })
  assert.equal(dom.assigned.length, 1)
  assert.match(dom.assigned[0], /_origin=1/)
  assert.equal(dom.slots.account_nav.innerHTML, "Guest")
}

{
  const dom = installDom({ cookie: "rs_signed_in=1", origin: true })
  await withFetch(async () => ({
    ok: true,
    json: async () => ({
      signed_in: true,
      csrf_token: "tok-123",
      reload_origin: true,
      fragments: {}
    })
  }), async () => {
    await buildController().connect()
  })
  assert.equal(dom.assigned.length, 0)
}

{
  const dom = installDom({ cookie: "rs_signed_in=1" })
  await withFetch(async () => ({
    ok: true,
    json: async () => ({
      signed_in: true,
      csrf_token: "tok-123",
      reload_origin: false,
      fragments: { account_nav: "<nav>Account</nav>" }
    })
  }), async () => {
    await buildController().connect()
  })
  assert.equal(dom.assigned.length, 0)
  assert.equal(dom.metas.find((meta) => meta.name === "csrf-token").content, "tok-123")
  assert.equal(dom.metas.find((meta) => meta.name === "csrf-param").content, "authenticity_token")
  assert.equal(dom.slots.account_nav.innerHTML, "<nav>Account</nav>")
}

console.log("publishable hydrate controller contract ok")
