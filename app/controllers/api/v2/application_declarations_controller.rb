module API
  module V2
    class ApplicationDeclarationsController < BaseController
      include Includes
      include CurrentAssignment

      REQUEST_TYPE = "declaration".freeze

      allowed_includes "application", "statement", "clawback_declaration", "paid_declaration", "delivery_partners"

      before_action :requested_includes
      before_action :resource_attributes
      before_action :ensure_current_provider

      def create
        service = Declarations::Create.new(
          application: current_assignment.application,
          type: params[:declaration_type],
          delivery_partners: resource_attributes.fetch(:delivery_partners, []),
          has_passed: resource_attributes[:has_passed],
        )

        perform(service) { render_declaration(service.declaration) }
      end

    private

      def render_declaration(declaration)
        application = ApplicationPresenter.new(current_assignment)

        render_document(
          DeclarationSerializer.new(
            DeclarationPresenter.new(declaration, application:),
            include: requested_includes,
          ).serializable_hash,
          status: :created,
        )
      end
    end
  end
end
