import { Controller } from "@hotwired/stimulus"

// Switches light/dark in place, with a cross-fade: sets <html data-theme>
// (which Pico follows) and the cookie the server reads to render it on later
// page loads. Without JavaScript the form submits to ThemesController instead.
export default class extends Controller {
  switch(event) {
    event.preventDefault()
    const theme = event.submitter.value
    document.cookie = `theme=${theme}; path=/; max-age=${20 * 365 * 24 * 60 * 60}; samesite=lax`

    // The pressed button is hidden once the theme changes; if it had focus
    // (keyboard use), hand focus to the button shown in its place.
    const hadFocus = document.activeElement === event.submitter
    const apply = () => {
      document.documentElement.dataset.theme = theme
      if (hadFocus) this.element.querySelector(`button:not([value="${theme}"])`).focus()
    }
    const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)").matches
    if (document.startViewTransition && !reduceMotion) {
      document.startViewTransition(apply)
    } else {
      apply()
    }
  }
}
