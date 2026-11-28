Rails.application.routes.draw do
  root "games#index"

  resources :games, only: %i[index new create show update] do
    resources :moves, only: :create
    resources :computer_moves, only: :create
    resource :advice, only: :create, controller: "advice"
    resources :messages, only: :create
    resources :katago_candidates, only: :create
    resource :score, only: :create
    resource :resignation, only: :create
  end

  resource :theme, only: :update

  get "up" => "rails/health#show", as: :rails_health_check
end
