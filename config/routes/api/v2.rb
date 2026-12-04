namespace :v2, defaults: { format: :json } do
  resources :applications, only: %i[index show] do
    member do
      put :accept
      put :reject
      put :defer
      put :resume
      put :withdraw
      put "revert-to-pending", action: :revert_to_pending
      put "change/:attribute", action: :change
    end
  end

  match "*path", to: "errors#not_found", via: :all
end
