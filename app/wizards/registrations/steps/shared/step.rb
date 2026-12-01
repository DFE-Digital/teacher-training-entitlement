module Registrations
  module Steps
    module Shared
      class Step
        include DfE::Wizard::Step
        include ActiveModel::Attributes
        include ActiveModel::Model

        attribute :step_answer, :string

        attribute :title, :string
        attribute :answer_display_name, :string
        attribute :answer_key, :string
        attribute :requires_answer, :boolean
        attribute :required_answer_message, :string
        attribute :multiple_answers, :boolean
        attribute :display_on_check_answers, :boolean
        attribute :requires_authentication, :boolean, default: true
        attribute :texts
        attribute :services
        attribute :answers
        attribute :answer_groups
        attribute :redirect_path, :string
        attribute :back_link_url, :string
        attribute :back_link_step, :string
        attribute :clear_keys_on_change

        validate :answer_must_be_present, if: :requires_answer

        def self.permitted_params = [:step_answer]

        def requires_authentication?
          requires_authentication
        end

        def serializable_data
          return {} if answer_key.blank?

          { answer_key => step_answer }
        end

        def redirect_target
          return if redirect_path.blank?

          redirect_path.gsub(/:([a-z_]+)/) do |placeholder|
            key = placeholder.delete_prefix(":")
            wizard.state_store[key] || placeholder
          end
        end

        def back_link_path
          return back_link_url if back_link_url.present?
          return wizard.resolve_step_path(back_link_step.to_sym) if back_link_step.present?

          wizard.previous_step_path
        end

        def partial_name
          name = self.class.name.demodulize.underscore
          self.class.name.start_with?("Registrations::Steps::Shared::") ? "shared/#{name}" : name
        end

      private

        def answer_must_be_present
          return if step_answer.present?

          errors.add(:step_answer, required_answer_message.presence || "Select an answer")
        end
      end
    end
  end
end
