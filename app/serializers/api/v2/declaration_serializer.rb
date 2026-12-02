module API
  module V2
    class DeclarationSerializer
      include JSONAPI::Serializer

      set_type :declaration
      set_id :id

      attributes :declaration_type, :status, :has_passed, :created_at, :updated_at

      has_one :application,
              serializer: ApplicationSerializer,
              id_method_name: :application_id,
              links: { related: ->(declaration) { "/api/v2/applications/#{declaration.application_id}" } }

      has_one :statement,
              serializer: StatementSerializer,
              id_method_name: :statement_id

      has_one :clawback_declaration,
              serializer: :declaration,
              record_type: :declaration,
              id_method_name: :clawback_declaration_id

      has_one :paid_declaration,
              serializer: :declaration,
              record_type: :declaration,
              id_method_name: :paid_declaration_id

      has_many :delivery_partners,
               serializer: DeliveryPartnerSerializer,
               id_method_name: :delivery_partner_ids
    end
  end
end
