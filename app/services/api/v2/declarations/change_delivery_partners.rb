module API
  module V2
    module Declarations
      # Replaces the selected delivery partners of a declaration: [primary, secondary].
      # Everything else (eligibility, availability of the partners) is delegated to
      # ::Declarations::ChangeDeliveryPartner, so nothing is saved when it fails.
      class ChangeDeliveryPartners
        include ActiveModel::Model
        include DeliveryPartnerList

        attr_reader :declaration, :delivery_partners

        def initialize(declaration:, delivery_partners:)
          @declaration = declaration
          @delivery_partners = delivery_partners
        end

        def call
          if declaration.is_a?(ClawbackDeclaration)
            errors.add(:base, I18n.t(:clawback_declaration_partners_not_changeable))
            return false
          end

          return false unless valid_delivery_partner_list?(delivery_partners)

          service = ::Declarations::ChangeDeliveryPartner.new(
            declaration:,
            delivery_partner_id: delivery_partners.first,
            secondary_delivery_partner_id: delivery_partners.second,
          )
          return true if service.change_delivery_partner

          errors.merge!(service.errors)
          false
        end
      end
    end
  end
end
