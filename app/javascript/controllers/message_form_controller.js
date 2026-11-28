import { Controller } from "@hotwired/stimulus"

// The chat's message form. Sending nothing does nothing (rather than the
// browser's "Please fill out this field" or the server's error), and the
// field clears once a message is sent: it's data-turbo-permanent (so
// refreshes keep what's being typed), so the redirect doesn't replace it.
//
// The field is a textarea that grows with its text (CSS field-sizing, or
// resize() where that's unsupported). With a keyboard and mouse, Enter sends
// and Shift+Enter starts a new line; on touch screens Enter is a new line
// and the Send button sends.
export default class extends Controller {
  static targets = ["field", "send"]

  connect() { this.resize() }

  sendOnEnter(event) {
    if (event.shiftKey || event.isComposing || window.matchMedia("(pointer: coarse)").matches) return

    event.preventDefault()
    // Not while Send is disabled (someone is thinking): the server would
    // refuse, and the field would be cleared anyway.
    if (!this.sendTarget.disabled) this.element.requestSubmit()
  }

  skipIfBlank(event) {
    if (this.fieldTarget.value.trim() === "") event.preventDefault()
  }

  clear(event) {
    if (!event.detail.success) return

    this.fieldTarget.value = ""
    this.resize()
  }

  resize() {
    if (CSS.supports("field-sizing", "content")) return

    const field = this.fieldTarget
    field.style.height = "auto"
    field.style.height = `${field.scrollHeight + field.offsetHeight - field.clientHeight}px`
  }
}
