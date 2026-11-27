import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Refreshes the page after a delay, for waits that end without anything
// being broadcast (a stuck computer turn or count timing out). If the wait
// ends normally, the morph removes this element and the timer is cancelled;
// a <meta http-equiv="refresh"> can't be cancelled that way.
export default class extends Controller {
  static values = { after: Number } // seconds

  connect() { this.schedule() }
  afterValueChanged() { this.schedule() }
  disconnect() { clearTimeout(this.timer) }

  schedule() {
    clearTimeout(this.timer)
    // A replace visit to the same URL is a Turbo page refresh, so it morphs.
    this.timer = setTimeout(() => Turbo.visit(location.href, { action: "replace" }), this.afterValue * 1000)
  }
}
