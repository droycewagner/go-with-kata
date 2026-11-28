import { Controller } from "@hotwired/stimulus"

// The left and right arrow keys step through the game, as the playback
// buttons do, except while typing (in the chat's message field).
export default class extends Controller {
  static targets = ["previous", "next"]

  previous(event) { this.#step(event, this.hasPreviousTarget && this.previousTarget) }
  next(event) { this.#step(event, this.hasNextTarget && this.nextTarget) }

  #step(event, link) {
    if (!link || event.target.closest?.("input, textarea, select, [contenteditable]")) return
    event.preventDefault()
    link.click()
  }
}
