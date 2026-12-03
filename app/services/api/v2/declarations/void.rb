module API
  module V2
    module Declarations
      # Voids a declaration (clawing it back when already paid) through the V1 strategy,
      # so eligibility, rollback and finance rules are shared. The reason is required and
      # must be one of VOID_REASONS.
      #
      # TODO: persist the reason as `declaration.state_reason` (on the clawback declaration
      # for a paid declaration). The column exists but its Postgres enum
      # (declaration_state_reasons) only allows "duplicate"; "declaration_error" needs a
      # migration and an analytics-review of config/analytics.yml before it can be stored.
      class Void
        include ActiveModel::Model

        VOID_REASONS = %w[declaration_error duplicate].freeze

        attr_reader :declaration, :reason

        def initialize(declaration:, reason:)
          @declaration = declaration
          @reason = reason
        end

        def call
          return invalid(I18n.t(:invalid_void_reason)) unless valid_reason?
          return invalid(I18n.t(:clawback_declaration_not_voidable)) if declaration.is_a?(ClawbackDeclaration)

          service = ::Declarations::VoidStrategy.for(declaration:)
          service.call
          errors.merge!(service.errors)
          errors.empty?
        end

      private

        def valid_reason?
          VOID_REASONS.include?(reason)
        end

        def invalid(message)
          errors.add(:base, message)
          false
        end
      end
    end
  end
end
