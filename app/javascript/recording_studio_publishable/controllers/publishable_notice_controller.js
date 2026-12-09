import { Controller } from "@hotwired/stimulus"

// A toast is fixed under the top nav, the same corner as an open phone menu.
// Close that menu so the message is not sitting on the open rows.
export default class extends Controller {
  connect() {
    document.querySelectorAll(".fp-button-group-menu[data-open='true']").forEach((element) => {
      const menu = this.application.getControllerForElementAndIdentifier(
        element,
        "flat-pack--button-group-menu"
      )
      menu?.close()
    })
  }
}
