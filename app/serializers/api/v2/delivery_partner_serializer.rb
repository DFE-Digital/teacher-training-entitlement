module API
  module V2
    # Minimal delivery partner resource, expanded by the delivery partner endpoints.
    class DeliveryPartnerSerializer
      include JSONAPI::Serializer

      set_type :delivery_partner
      set_id :ecf_id

      attribute :name
    end
  end
end
