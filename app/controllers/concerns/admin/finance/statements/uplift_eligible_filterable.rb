module Admin
  module Finance
    module Statements
      module UpliftEligibleFilterable
        extend ActiveSupport::Concern

      private

        def uplift_eligible_filter
          case params[:uplift_eligible].to_s.downcase
          when "yes" then true
          when "no" then false
          end
        end
      end
    end
  end
end
