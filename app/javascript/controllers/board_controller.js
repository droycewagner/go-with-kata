import { Controller } from "@hotwired/stimulus"

// On touch screens a tap only picks a point, showing the stone there, and a
// second tap on it plays: a 19x19 board on a phone has points too small to
// hit reliably. A mouse plays on the first click. The pick survives refresh
// morphs (which reset the board's classes) until a move is played.
//
// Buttons elsewhere that play a move (KataGo's candidates, the moves in
// Claude's answers) carry data-board-preview: pointing at one, or focusing
// it, shows the stone on its point as hovering the point would.
export default class extends Controller {
  preview(event) {
    const button = event.target.closest?.("[data-board-preview]")
    if (!button || button.disabled) return

    this.unpreview()
    this.element.querySelector(`.point[data-coordinate="${button.dataset.boardPreview}"]:not(:disabled)`)
      ?.classList.add("point--previewed")
  }

  unpreview() {
    this.element.querySelectorAll(".point--previewed").forEach((point) => point.classList.remove("point--previewed"))
  }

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
