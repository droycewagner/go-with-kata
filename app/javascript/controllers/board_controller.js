import { Controller } from "@hotwired/stimulus"

// On touch screens a tap only picks a point, showing the stone there, and a
// second tap on it plays: a 19x19 board on a phone has points too small to
// hit reliably. A mouse plays on the first click. The pick survives refresh
// morphs (which reset the board's classes) until a move is played.
export default class extends Controller {
  tap(event) {
    const point = event.target.closest(".point")
    if (!point || point.disabled || !window.matchMedia("(pointer: coarse)").matches) return

    if (point.dataset.coordinate === this.picked) {
      this.picked = null // the second tap: let the form submit
      return
    }
    event.preventDefault()
    this.picked = point.dataset.coordinate
    this.restore()
  }

  restore() {
    this.element.querySelectorAll(".point--picked").forEach((point) => point.classList.remove("point--picked"))
    if (this.picked) {
      this.element.querySelector(`.point[data-coordinate="${this.picked}"]:not(:disabled)`)?.classList.add("point--picked")
    }
  }
}
