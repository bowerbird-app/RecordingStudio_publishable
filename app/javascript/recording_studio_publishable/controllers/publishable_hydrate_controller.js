import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String, hintCookie: String }

  connect() {
    if (!this.hintCookiePresent()) return

    return this.hydrate()
  }

  hintCookiePresent() {
    const name = this.hintCookieValue
    if (!name) return false

    return document.cookie.split(";").some((part) => {
      const cookie = part.trim()
      return cookie === name || cookie.startsWith(`${name}=`)
    })
  }

  async hydrate() {
    const response = await fetch(this.urlValue, {
      credentials: "same-origin",
      headers: { Accept: "application/json" }
    })
    if (!response.ok) return

    const payload = await response.json()
    if (!payload.signed_in) {
      this.clearHintCookie()
      return
    }

    if (payload.reload_origin) {
      this.reloadFromOrigin()
      return
    }

    this.writeCsrfTags(payload.csrf_token)
    this.swapFragments(payload.fragments || {})
  }

  clearHintCookie() {
    const name = this.hintCookieValue
    if (!name) return

    document.cookie = `${name}=; Max-Age=0; path=/`
  }

  reloadFromOrigin() {
    const url = new URL(window.location.href)
    if (url.searchParams.get("_origin") === "1") return

    url.searchParams.set("_origin", "1")
    window.location.assign(url.toString())
  }

  writeCsrfTags(token) {
    if (!token) return

    this.upsertMeta("csrf-token", token)
    this.upsertMeta("csrf-param", "authenticity_token")
  }

  upsertMeta(name, content) {
    let meta = document.querySelector(`meta[name="${name}"]`)
    if (!meta) {
      meta = document.createElement("meta")
      meta.setAttribute("name", name)
      document.head.appendChild(meta)
    }
    meta.setAttribute("content", content)
  }

  swapFragments(fragments) {
    Object.entries(fragments).forEach(([slot, html]) => {
      document.querySelectorAll(`[data-publishable-hydrate-slot="${slot}"]`).forEach((element) => {
        element.innerHTML = html
      })
    })
  }
}
