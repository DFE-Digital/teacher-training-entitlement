module API
  module V2
    module Declarations
      # Voids a declaration (clawing it back when already paid) through the V1 strategy,
      # so eligibility, rollback and finance rules are shared. The reason is required and
      # must be one of VOID_REASONS.
      #
      # The reason is persisted as `state_reason`: on the clawback declaration when the
      # declaration was paid (the paid declaration is left unchanged), otherwise on the
      # voided declaration itself.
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

          service = ::Declarations::VoidStrategy.for(declaration:, reason:)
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
