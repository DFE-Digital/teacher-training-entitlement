module API
  module V2
    class DeclarationsController < BaseController
      include Includes
      include Filters
      include Pagination

      REQUEST_TYPE = "declaration".freeze
      # Dasherized, as rendered; includes the clawback declaration states.
      STATUSES = (Declaration.states.keys | ClawbackDeclaration.states.keys).map(&:dasherize).freeze
      PAGE_KEYS = [
        { name: "created_at", sql: "declarations.created_at", direction: :asc, type: :time },
        { name: "id", sql: "declarations.ecf_id", direction: :asc, type: :uuid },
      ].freeze

      allowed_includes "application", "statement", "clawback_declaration", "paid_declaration", "delivery_partners"
      allowed_filters :application_id, :statement_id, :status

      single_resource_actions :show, :void, :change_delivery_partners

      before_action :requested_includes
      before_action :resource_attributes, only: %i[void change_delivery_partners]
      before_action :page_size, only: :index
      before_action :ensure_declaration_belongs_to_provider, only: %i[void change_delivery_partners]

      def index
        scope = declarations_query(**filters).scope.select("declarations.*")
        records = paginate(scope, keys: PAGE_KEYS)

        render_document(
          DeclarationSerializer.new(
            DeclarationPresenter.preload(records, lead_provider: current_lead_provider),
            include: requested_includes,
            links: pagination_links,
          ).serializable_hash,
        )
      end

      def show
        render_declaration(declaration)
      end

      def void
        perform(Declarations::Void.new(declaration:, reason: resource_attributes[:reason])) { render_declaration(declaration.reload) }
      end

      def change_delivery_partners
        service = Declarations::ChangeDeliveryPartners.new(
          declaration:,
          delivery_partners: resource_attributes[:delivery_partners],
        )

        perform(service) { render_declaration(declaration.reload) }
      end

    private

      def declarations_query(**conditions)
        ::Declarations::Query.new(
          lead_provider: current_lead_provider,
          include_transferred_applications: Feature.lp_transferred_declarations_visibility?,
          **conditions.compact,
        )
      end

      def declaration
        @declaration ||= declarations_query.declaration(ecf_id: params[:id])
      end

      def filters
        {
          application_id: list_filter(:application_id, format: UUID_FORMAT),
          statement_id: list_filter(:statement_id, format: UUID_FORMAT),
          state: list_filter(:status, allowed: STATUSES)&.map { |status| status.tr("-", "_") },
        }
      end

      def render_declaration(declaration)
        presenter = DeclarationPresenter.preload(declaration, lead_provider: current_lead_provider).first

        render_document(DeclarationSerializer.new(presenter, include: requested_includes).serializable_hash)
      end

      # Only the provider that made a declaration may change it, even when transferred
      # declarations are visible (as in V1).
      def ensure_declaration_belongs_to_provider
        raise API::BaseController::ForbiddenError unless declaration.lead_provider == current_lead_provider
      end
    end
  end
end
