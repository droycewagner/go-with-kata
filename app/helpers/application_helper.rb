module ApplicationHelper
  APP_NAME = "Go with Kata"

  # "Game 3 · Go with Kata", or just the app's name.
  def page_title(page = nil)
    [ page, APP_NAME ].compact.join(" · ")
  end

  ICON_SHAPES = {
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
    moon: '<path d="M20.5 14.5A8.5 8.5 0 1 1 9.5 3.5a7 7 0 0 0 11 11z"/>',
    send: '<path d="M12 19V5M5 12l7-7 7 7"/>',
    first: '<path d="M6 5v14M18 6l-7 6 7 6"/>',
    previous: '<path d="M15 6l-6 6 6 6"/>',
    next: '<path d="M9 6l6 6-6 6"/>',
    last: '<path d="M18 5v14M6 6l7 6-7 6"/>'
  }.freeze

  # A line icon in the current text color (the light/dark toggle, Send,
  # playback).
  def icon(name)
    tag.svg(ICON_SHAPES.fetch(name).html_safe, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
      "stroke-width": 2, "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": true)
  end
end
