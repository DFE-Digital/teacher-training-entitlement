module Registrations
  module Steps
    module Shared
      class RadioButtons < Step
        attribute :requires_answer, :boolean, default: true

        validate :answer_must_be_configured, if: -> { step_answer.present? }
      end
    end
  end
end
