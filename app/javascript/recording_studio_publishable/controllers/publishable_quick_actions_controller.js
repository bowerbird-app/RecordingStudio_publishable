import { Controller } from "@hotwired/stimulus"

// The trigger node stays. A publish replaces only the label, then this
// copies the new style onto that node.
//
// A blank alert is left out of the HTML so it cannot stretch this control
// inside a button group. Turbo still updates `.publishable-quick-actions-alert`,
// so connect adds that hook above the trigger, out of the row.
export default class extends Controller {
  static targets = ["state"]
  static values = { recordingClass: String }

  connect() {
    this.ensureAlertTarget()
  }

  ensureAlertTarget() {
    if (this.element.querySelector(".publishable-quick-actions-alert")) return

    const recordingClass = this.recordingClassValue
    if (!recordingClass || !this.element.id) return

    const alert = document.createElement("div")
    alert.id = `${this.element.id}_alert`
    alert.className = [
      "publishable-quick-actions-alert",
      recordingClass,
      "absolute",
      "bottom-full",
      "left-0",
      "z-50"
    ].join(" ")
    this.element.prepend(alert)
  }

  stateTargetConnected(element) {
    const trigger = this.element.querySelector("[data-flat-pack--button-dropdown-target='trigger']")
    if (!trigger) return

    const style = element.dataset.style
    if (style) trigger.dataset.fpStyle = style

    const press = element.dataset.press
    trigger.classList.toggle("fp-button-flat", press === "flat")
    trigger.classList.toggle("fp-button-raised", press === "raised")

    const menu = this.element.querySelector("[data-flat-pack--button-dropdown-target='menu']")
    const label = element.textContent.trim()
    if (menu && label && menu.hasAttribute("aria-label")) menu.setAttribute("aria-label", label)
  }
}
