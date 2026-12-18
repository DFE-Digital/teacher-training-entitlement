module Registrations
  module Steps
    module Shared
      class Step
        include DfE::Wizard::Step
        include ActiveModel::Attributes
        include ActiveModel::Model

        # Keep arrays intact for checkbox steps; radio button values are
        # compared as strings during option validation.
        attribute :step_answer

        # Question heading shown by the shared form partials.
        attribute :title, :string
        # Label used for this answer on the check-answers page.
        attribute :answer_display_name, :string
        # State-store key for this step's submitted answer.
        attribute :answer_key, :string
        # Whether validation requires the applicant to submit an answer.
        attribute :requires_answer, :boolean
        # Custom validation text shown when a required answer is missing.
        attribute :required_answer_message, :string
        # Whether the checkbox partial accepts more than one selected answer.
        attribute :multiple_answers, :boolean
        # Whether to discard this step's saved answer before displaying it.
        attribute :clear_answer_before_show, :boolean, default: false
        # Whether this answer is included in the check-answers summary.
        attribute :display_on_check_answers, :boolean
        # Whether an applicant must be signed in to view or submit this step.
        attribute :requires_authentication, :boolean, default: true
        # Additional text blocks rendered above or below the form controls.
        attribute :texts
        # Services run by the wizard at the configured execution point.
        attribute :services
        # Flat list of answer options used by radio-button and checkbox steps.
        attribute :answers
        # Radio-button options grouped under headings.
        attribute :answer_groups
        # Redirect path after submission; :tokens are replaced from wizard state.
        attribute :redirect_path, :string
        # Explicit URL used by the step's back link.
        attribute :back_link_url, :string
        # Step slug used to build the back link within the current wizard.
        attribute :back_link_step, :string
        # State-store keys removed when this answer changes.
        attribute :clear_keys_on_change

        validate :answer_must_be_present, if: :requires_answer

        # Shared step forms submit a single answer under this generic param;
        # the step's configured answer_key determines where it is stored.
        def self.permitted_params = [:step_answer]

        # Returns the configured sign-in requirement for this step.
        def requires_authentication?
          requires_authentication
        end

        # Overrides DfE::Wizard::Step serialization so the shared `step_answer`
        # is stored under this step's configured answer key.
        def serializable_data
          return {} if answer_key.blank?

          { answer_key => step_answer }
        end

        # Builds the configured redirect path, replacing :placeholders with
        # values from the wizard's state store when they are available.
        def redirect_target
          return if redirect_path.blank?

          redirect_path.gsub(/:([a-z_]+)/) do |placeholder|
            key = placeholder.delete_prefix(":")
            wizard.state_store[key] || placeholder
          end
        end

        # Resolves an explicitly configured back link, or falls back to the
        # wizard's previous step when no destination was configured.
        def back_link_path
          return back_link_url if back_link_url.present?
          return wizard.resolve_step_path(back_link_step.to_sym) if back_link_step.present?

          wizard.previous_step_path
        end

        # Derives the view partial from the concrete step class name.
        def partial_name
          name = self.class.name.demodulize.underscore
          self.class.name.start_with?("Registrations::Steps::Shared::") ? "shared/#{name}" : name
        end

      private

        # Collects allowed option values from both flat answers and grouped
        # radio-button answer configuration.
        def configured_answer_values
          options = Array(answers) + Array(answer_groups).flat_map { |group| Array(group.with_indifferent_access[:answers]) }
          options.filter_map do |answer|
            answer = answer.with_indifferent_access
            answer[:value]&.to_s unless answer[:disabled]
          end
        end

        # Rejects submitted values that are not present in this step's options.
        def answer_must_be_configured
          submitted_values = Array(step_answer).map(&:to_s)
          return if (submitted_values - configured_answer_values).empty?

          errors.add(:step_answer, "Select a valid answer")
        end

        # Enforces the required-answer setting and uses its configured message
        # when present.
        def answer_must_be_present
          return if step_answer.present?

          errors.add(:step_answer, required_answer_message.presence || "Select an answer")
        end
      end
    end
  end
end
