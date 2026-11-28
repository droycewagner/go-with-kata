import { Controller } from "@hotwired/stimulus"

// The chat's message form. Sending nothing does nothing (rather than the
// browser's "Please fill out this field" or the server's error), and the
// field clears once a message is sent: it's data-turbo-permanent (so
// refreshes keep what's being typed), so the redirect doesn't replace it.
export default class extends Controller {
  static targets = ["field"]

  skipIfBlank(event) {
    if (this.fieldTarget.value.trim() === "") event.preventDefault()
  }

  clear(event) {
    if (event.detail.success) this.fieldTarget.value = ""
  }
}
