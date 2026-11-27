# Light or dark mode, remembered in a cookie; the layout puts it on
# <html data-theme>, which Pico follows (without it, the system setting).
class ThemesController < ApplicationController
  THEMES = %w[light dark].freeze

  def update
    theme = params.expect(:theme).presence_in(THEMES) or raise ActionController::BadRequest
    cookies.permanent[:theme] = theme
    redirect_back_or_to root_path
  end
end
