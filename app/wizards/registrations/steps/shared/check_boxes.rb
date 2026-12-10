module Registrations
  module Steps
    module Shared
      class CheckBoxes < Step
        validate :answer_must_be_configured, if: -> { step_answer.present? }

        def self.permitted_params = [:step_answer, { step_answer: [] }]

        def multiple_answers
          configured_value = attributes["multiple_answers"]
          return configured_value unless configured_value.nil?

          Array(answers).size > 1
        end

        # The GOV.UK checkbox fieldset submits a hidden blank value when
        # multiple answers are enabled. Drop it before validation and storage.
        def step_answer=(value)
          super(value.is_a?(Array) ? value.compact_blank : value)
        end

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
