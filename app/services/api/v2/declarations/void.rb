module API
  module V2
    module Declarations
      # Voids a declaration (clawing it back when already paid) through the V1 strategy,
      # so eligibility, rollback and finance rules are shared. The optional reason is
      # validated but not yet stored: there is no void reason catalogue.
      class Void
        include ActiveModel::Model

        MAX_REASON_LENGTH = 500

        attr_reader :declaration, :reason

        def initialize(declaration:, reason: nil)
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
          reason.nil? || (reason.is_a?(String) && reason.present? && reason.length <= MAX_REASON_LENGTH)
        end

        def invalid(message)
          errors.add(:base, message)
          false
        end
      end
    end
  end
end
