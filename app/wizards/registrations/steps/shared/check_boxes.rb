module Registrations
  module Steps
    module Shared
      class CheckBoxes < Step
        validate :answer_must_be_configured, if: -> { step_answer.present? }

      private

        def answer_must_be_configured
          submitted_values = Array(step_answer).map(&:to_s)
          return if requires_answer && (submitted_values & configured_answer_values).empty?

          super
        end

        def answer_must_be_present
          return if (Array(step_answer).map(&:to_s) & configured_answer_values).any?

          errors.add(:step_answer, required_answer_message.presence || "Select an answer")
        end
      end
    end
  end
end
