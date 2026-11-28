import { Controller } from "@hotwired/stimulus"

// Clears the chat's message field once a message is sent. The field is
// data-turbo-permanent (so refreshes keep what's being typed), which also
// means the redirect after sending doesn't replace it.
export default class extends Controller {
  static targets = ["field"]

  clear(event) {
    if (event.detail.success) this.fieldTarget.value = ""
  }
}
