Rails.application.routes.draw do
  root "games#index"

  resources :games, only: %i[index create show] do
    resources :moves, only: :create
    resource :claude_move, only: :create
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
