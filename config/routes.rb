Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    get "health", to: "health#show"

    resources :documents, only: %i[create show] do
      member do
        get :status
      end
    end

    resources :articles, only: %i[index show update] do
      member do
        post :regenerate
      end
    end

    resources :generation_jobs, only: %i[show]
  end
end
