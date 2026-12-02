module API
  module V2
    # Shapes a declaration for DeclarationSerializer. The application is presented
    # for the requesting provider, so it is supplied by the caller.
    class DeclarationPresenter
      attr_reader :declaration, :application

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
