import { Controller } from "@hotwired/stimulus"

// Keeps the chat where the reader left it when Turbo morphs the page (a
// morph otherwise resets it to the newest entry), so a refresh (KataGo
// moving) doesn't pull the reader down. A new message (an answer to Ask KataGo or Ask
// Claude, which come from a click) scrolls to the newest entry; so does
// already being there.
//
// The log is column-reverse: scrollTop is 0 at the newest entry (the bottom)
// and negative above it, so the place is kept as a distance from the top.
export default class extends Controller {
  static values = { latestMessage: String }

  connect() { this.save() }

  save() {
    const log = this.element
    this.fromTop = log.scrollHeight - log.clientHeight + log.scrollTop
    this.atBottom = log.scrollTop > -2
    this.savedMessage = this.latestMessageValue
  }

  restore() {
    const log = this.element
    if (this.atBottom || this.latestMessageValue !== this.savedMessage) {
      log.scrollTop = 0
    } else {
      log.scrollTop = this.fromTop - (log.scrollHeight - log.clientHeight)
    }
    this.save()
  }
}
