class ApplicationController < ActionController::Base
  # The first versions with HTML's command attributes, which open the New game
  # dialog. (The players' menu also uses CSS anchor positioning, but without
  # it the menu only lands in the middle of the screen.)
  allow_browser versions: { chrome: 135, firefox: 144, safari: 26.2, opera: 120, ie: false }
  stale_when_importmap_changes
end
