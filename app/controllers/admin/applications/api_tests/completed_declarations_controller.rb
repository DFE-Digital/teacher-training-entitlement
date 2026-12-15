module Admin
  module Applications
    module APITests
      class CompletedDeclarationsController < APITestsController
        NO_DELIVERY_PARTNER_OPTION = "no_delivery_partner".freeze

        before_action :set_delivery_partners

        def create
          no_delivery_partner = form_params[:delivery_partner_id] == NO_DELIVERY_PARTNER_OPTION
          delivery_partner = DeliveryPartner.find(form_params[:delivery_partner_id]) unless no_delivery_partner

          @response = ::APITests::CompletedDeclaration.new(
            application: @application,
            delivery_partner:,
            no_delivery_partner:,
            has_passed: form_params[:has_passed],
          ).call
        end

      private

        def set_delivery_partners
          @delivery_partners = @application.lead_provider.delivery_partners.order(created_at: :desc)
        end

        def form_params
          params.require(:form).permit(:delivery_partner_id)
        end
      end
    end
  end
end
