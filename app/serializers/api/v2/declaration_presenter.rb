module API
  module V2
    # Shapes a declaration for DeclarationSerializer. The application is presented
    # for the requesting provider, so it is supplied by the caller.
    class DeclarationPresenter
      PRELOADS = %i[statement delivery_partner secondary_delivery_partner participant_outcomes].freeze
      RELATED_PRELOADS = { clawback_declaration: PRELOADS, paid_declaration: PRELOADS }.freeze

      attr_reader :declaration, :application

      # Presents declarations for the requesting provider with their associations (and the
      # provider's view of each application, including its updated_at) loaded in bulk, so
      # list endpoints issue a fixed number of queries.
      def self.preload(declarations, lead_provider:)
        declarations = Array(declarations)
        ActiveRecord::Associations::Preloader.new(records: declarations, associations: [*PRELOADS, RELATED_PRELOADS]).call

        application_ids = declarations.map(&:application_id).uniq
        assignments = Applications::Query.new(lead_provider:, filters: { application_ids: }).scope.index_by(&:application_id)
        outcomes = Applications::OutcomesQuery.new(lead_provider:, application_ids:).call
        applications = assignments.transform_values { |assignment| ApplicationPresenter.new(assignment, outcome: outcomes[assignment.application_id]) }

        # Invariant: Declarations::Query only returns declarations the provider has an
        # assignment for (including transferred ones), so the fetch cannot miss; a KeyError
        # here signals a query/visibility bug and is deliberately not swallowed.
        declarations.map { |declaration| new(declaration, application: applications.fetch(declaration.application_id)) }
      end

      delegate :declaration_type, :created_at, :updated_at, :statement, :delivery_partners, to: :declaration

      def initialize(declaration, application:)
        @declaration = declaration
        @application = application
      end

      def id
        declaration.ecf_id
      end

      def status
        declaration.state.dasherize
      end

      def has_passed
        declaration.participant_outcomes.max_by { |outcome| [outcome.created_at, outcome.id] }&.has_passed?
      end

      def application_id
        application.id
      end

      def statement_id
        statement&.ecf_id
      end

      def clawback_declaration_id
        declaration.clawback_declaration&.ecf_id
      end

      def paid_declaration_id
        declaration.paid_declaration&.ecf_id
      end

      def clawback_declaration
        related(declaration.clawback_declaration)
      end

      def paid_declaration
        related(declaration.paid_declaration)
      end

      def delivery_partner_ids
        delivery_partners.map(&:ecf_id)
      end

    private

      def related(other)
        other && self.class.new(other, application:)
      end
    end
  end
end
