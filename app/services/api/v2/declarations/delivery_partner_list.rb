module API
  module V2
    module Declarations
      # Shared shape rules for the `delivery_partners` attribute: one or two distinct
      # delivery partner ids, the first being the primary partner and the second the secondary.
      module DeliveryPartnerList
        MAX_DELIVERY_PARTNERS = 2

      private

        # Adds an error to `errors` and returns false when the list is malformed.
        def valid_delivery_partner_list?(delivery_partners)
          if !delivery_partners.is_a?(Array) || delivery_partners.size > MAX_DELIVERY_PARTNERS || !delivery_partners.all?(String)
            errors.add(:base, I18n.t(:invalid_delivery_partners))
          elsif delivery_partners.uniq.size != delivery_partners.size
            errors.add(:base, I18n.t(:duplicate_delivery_partners))
          end

          errors.empty?
        end
      end
    end
  end
end
