import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["timeZone", "unpublishAt"]
  static values = { neverLabel: String }

  connect() {
    this.applyTimeZoneDefault()
    this.watchUnpublish()
    this.syncNever()
  }

  disconnect() {
    this.unwatchUnpublish()
  }

  applyTimeZoneDefault() {
    if (!this.hasTimeZoneTarget) return

    const select = this.timeZoneTarget
    if (select.value) return

    const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone
    if (!timeZone) return

    for (let index = 0; index < select.options.length; index++) {
      if (select.options[index].value !== timeZone) continue

      select.selectedIndex = index
      select.dispatchEvent(new Event("change", { bubbles: true }))
      return
    }
  }

  watchUnpublish() {
    if (!this.hasUnpublishAtTarget || this.watchingUnpublish) return

    const input = this.unpublishAtTarget
    this.originalType = this.originalType || input.type || "datetime-local"
    this.originalPlaceholder = this.originalPlaceholder ?? (input.getAttribute("placeholder") || "")
    this.onUnpublishFocus = () => this.openUnpublishPicker()
    this.onUnpublishSync = () => this.syncNever()
    input.addEventListener("focus", this.onUnpublishFocus)
    input.addEventListener("blur", this.onUnpublishSync)
    input.addEventListener("change", this.onUnpublishSync)
    input.addEventListener("input", this.onUnpublishSync)
    this.watchingUnpublish = true
  }

  unwatchUnpublish() {
    if (!this.hasUnpublishAtTarget || !this.watchingUnpublish) return

    const input = this.unpublishAtTarget
    input.removeEventListener("focus", this.onUnpublishFocus)
    input.removeEventListener("blur", this.onUnpublishSync)
    input.removeEventListener("change", this.onUnpublishSync)
    input.removeEventListener("input", this.onUnpublishSync)
    this.watchingUnpublish = false
  }

  openUnpublishPicker() {
    this.restoreUnpublishType()
    const input = this.unpublishAtTarget
    if (typeof input.showPicker !== "function") return

    try {
      input.showPicker()
    } catch (_error) {
    }
  }

  syncNever() {
    if (!this.hasUnpublishAtTarget) return

    const input = this.unpublishAtTarget
    if (input.value || document.activeElement === input) {
      this.restoreUnpublishType()
      return
    }

    if (input.type !== "text") input.type = "text"
    input.value = ""
    input.setAttribute("placeholder", this.neverLabelValue || "Never")
  }

  restoreUnpublishType() {
    if (!this.hasUnpublishAtTarget) return

    const input = this.unpublishAtTarget
    const originalType = this.originalType || "datetime-local"
    if (input.type !== originalType) input.type = originalType
    input.setAttribute("placeholder", this.originalPlaceholder || "")
  }
}
