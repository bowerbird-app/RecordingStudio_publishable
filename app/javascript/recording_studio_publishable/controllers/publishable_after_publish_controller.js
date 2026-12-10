import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = {
    modalId: String,
    after: String
  }

  connect() {
    if (this.hasAfterValue && this.afterValue) {
      this.openAfterClose(this.afterValue)
      return
    }

    this.openModal()
  }

  disconnect() {
    this.stopWatching()
  }

  openAfterClose(screenId) {
    const screen = document.getElementById(screenId)
    if (!screen || screen.classList.contains("hidden")) {
      this.openModal()
      return
    }

    this.observer = new MutationObserver(() => {
      if (!screen.isConnected || screen.classList.contains("hidden")) {
        this.stopWatching()
        this.openModal()
      }
    })
    this.observer.observe(screen, { attributes: true, attributeFilter: ["class"] })
  }

  openModal() {
    const modal = document.getElementById(this.modalIdValue)
    if (!modal) return

    const controller = this.application.getControllerForElementAndIdentifier(modal, "flat-pack--modal")
    if (controller) {
      controller.open()
      return
    }

    requestAnimationFrame(() => {
      const later = this.application.getControllerForElementAndIdentifier(modal, "flat-pack--modal")
      later?.open()
    })
  }

  stopWatching() {
    this.observer?.disconnect()
    this.observer = null
  }
}
