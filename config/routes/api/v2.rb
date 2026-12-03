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

  post "applications/:id/declarations/:declaration_type",
       to: "application_declarations#create",
       constraints: { declaration_type: /started|retained-1|retained-2|completed/ }

  resources :declarations, only: %i[index show] do
    member do
      put :void
      put "change-delivery-partners", action: :change_delivery_partners
    end
  end

  match "*path", to: "errors#not_found", via: :all
end
