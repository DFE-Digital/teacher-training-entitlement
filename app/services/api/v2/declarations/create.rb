module API
  module V2
    module Declarations
      # Records a started, retained or completed declaration for an application.
      # Everything not supplied by the client is derived from the application:
      # the declaration date is the time of the request. The type is explicit
      # (started, retained-1, retained-2 or completed).
      class Create
        include ActiveModel::Model

        MAX_DELIVERY_PARTNERS = 2

        attr_reader :application, :type, :delivery_partners, :has_passed, :declaration

        def initialize(application:, type:, delivery_partners: [], has_passed: nil)
          @application = application
          @type = type.to_s
          @delivery_partners = delivery_partners
          @has_passed = has_passed
        end

        def call
          return invalid(I18n.t(:invalid_delivery_partners)) unless valid_delivery_partners?
          return invalid(I18n.t(:duplicate_delivery_partners)) if delivery_partners.uniq.size != delivery_partners.size
          return invalid(I18n.t(:invalid_has_passed)) unless valid_has_passed?

          service = ::Declarations::Create.new(
            application:,
            declaration_type: type,
            declaration_date: Time.current.rfc3339,
            has_passed:,
            delivery_partner_id: delivery_partners.first,
            secondary_delivery_partner_id: delivery_partners.second,
          )
          if service.call
            @declaration = service.declaration
            true
          else
            errors.merge!(service.errors)
            false
          end
        end

      private

        def valid_delivery_partners?
          delivery_partners.is_a?(Array) &&
            delivery_partners.size <= MAX_DELIVERY_PARTNERS &&
            delivery_partners.all?(String)
        end

        # Completed declarations need a JSON boolean (or "true"/"false") result.
        def valid_has_passed?
          return true unless type == Milestone::COMPLETED

          [true, false, "true", "false"].include?(has_passed)
        end

        def invalid(message)
          errors.add(:base, message)
          false
        end
      end
    end
  end
end
