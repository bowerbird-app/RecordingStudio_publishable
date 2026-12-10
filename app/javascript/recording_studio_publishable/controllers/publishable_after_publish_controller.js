import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = {
    modalId: String,
    after: String
  }

  connect() {
    this.toastShown = false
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
    if (!modal) {
      this.showToast()
      return
    }

    this.watchUntilHidden(modal)
    const controller = this.application.getControllerForElementAndIdentifier(modal, "flat-pack--modal")
    if (controller) {
      controller.open()
      return
    }

    requestAnimationFrame(() => {
      const later = this.application.getControllerForElementAndIdentifier(modal, "flat-pack--modal")
      if (later) {
        later.open()
        return
      }

      this.showToast()
    })
  }

  watchUntilHidden(modal) {
    this.hideObserver = new MutationObserver(() => {
      if (modal.classList.contains("hidden")) this.showToast()
    })
    this.hideObserver.observe(modal, { attributes: true, attributeFilter: ["class"] })
  }

  showToast() {
    if (this.toastShown) return

    this.toastShown = true
    this.stopWatching()
    const template = this.element.querySelector("template")
    if (!template) return

    document.body.appendChild(template.content.cloneNode(true))
  }

  stopWatching() {
    this.observer?.disconnect()
    this.observer = null
    this.hideObserver?.disconnect()
    this.hideObserver = null
  }
}
