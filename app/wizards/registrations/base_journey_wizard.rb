# require "dfe/wizard/steps_processor/base"

module Registrations
  class BaseJourneyWizard
    module StepConfiguration
      def self.included(base)
        base.extend(ClassMethods)
      end

      module ClassMethods
        def configure_step(step_id, **configuration)
          step_configurations[step_id.to_sym] = configuration
        end

        def step_configurations
          @step_configurations ||= {}
        end
      end

      def step_configurations
        @step_configurations ||= self.class.step_configurations.transform_values do |configuration|
          configuration.transform_values do |value|
            value.is_a?(Proc) ? value.call(self) : value
          end
        end
      end
    end

    include StepConfiguration
    include DfE::Wizard

    attr_reader :course, :current_user

    def initialize(session:, course: nil, current_step: nil, current_step_params: {}, current_user: nil)
      @course = course
      @current_user = current_user
      @shared_wizards = []
      repository = DfE::Wizard::Repository::Session.new(session:, key: :registrations)
      super(
        state_store: JourneyStateStore.new(repository:),
        current_step: current_step&.to_s&.underscore&.to_sym,
        current_step_params:,
      )
    end

    def journey_slug
      course&.identifier
    end

    def step_requires_authentication?
      return true unless current_step.respond_to?(:requires_authentication?)

      current_step.requires_authentication?
    end

    def prepare_for_entry!
      preserved_state = state_store.read.slice(*state_keys_to_preserve_on_entry)

      state_store.clear
      state_store.write(preserved_state) if preserved_state.present?
    end

    def save_current_step
      step = current_step
      return super unless step.is_a?(Steps::Shared::Step)

      previous_answer = state_store.read[step.answer_key] if step.answer_key.present?
      answer_changed = previous_answer != step.step_answer

      return false unless super
      return true unless answer_changed && step.clear_keys_on_change.present?

      clear_state_keys(step.clear_keys_on_change)
      true
    end

    def route_strategy
      DfE::Wizard::RouteStrategy::DynamicRoutes.new(
        state_store:,
        path_builder: ->(step_id, _state, _helpers, _options) { "/registrations/#{journey_slug}/#{step_id.to_s.dasherize}" },
      )
    end

    def current_step
      super.tap do |step|
        configure_step(step) if step.is_a?(Steps::Shared::Step)
      end
    end

    def step(step_id)
      super.tap do |step|
        configure_step(step) if step.is_a?(Steps::Shared::Step)
      end
    end

    def current_step_params
      params = super
      step_class = find_step(current_step_name)
      return params.except(:step_answer, "step_answer") unless step_class <= Steps::Shared::Step

      params
    end

    def raw_step_data(step_id)
      step_class = find_step(step_id)
      return super unless step_class <= Steps::Shared::Step

      answer_key = find_step_configuration(step_id)&.dig(:answer_key).to_s
      stored_state = state_store.read
      return {} unless answer_key.present? && stored_state.key?(answer_key)

      { "step_answer" => stored_state[answer_key] }
    end

    def execute_services(execute_point:)
      service_config = find_step_configuration(current_step_name)&.dig(:services) || []
      service_config.select { |c| c[:execute_point] == execute_point }&.each do |config|
        service_class = config[:class_name]
        service_class = service_class.call(self) if service_class.respond_to?(:call)
        service_class.new(wizard: self).call
      end
    end

    def configure_step(step)
      config = find_step_configuration(step.step_id)
      if step.is_a?(Steps::Shared::Step) && config.nil?
        raise ArgumentError, "Missing configuration for shared step `#{step.step_id}'"
      end

      step.assign_attributes(config || {})
    end

    def permitted_params
      step_class = find_step(current_step_name)
      return step_class.permitted_params unless step_class <= Steps::Shared::Step
      return %i[step_answer institution_search] if step_class <= Steps::Shared::ChooseInstitution

      [:step_answer]
    end

  protected

    def state_keys_to_preserve_on_entry
      []
    end

    def add_shared_wizard(shared_wizard)
      @shared_wizards << shared_wizard

      shared_wizard.add_to_graph
    end

  private

    def find_step_configuration(step_name)
      step_configurations[step_name] ||
        @shared_wizards.filter_map { |wizard| wizard.step_configurations[step_name] }.first
    end

    def clear_state_keys(keys)
      remaining_state = state_store.read.except(*keys.map(&:to_s))

      state_store.clear
      state_store.write(remaining_state) if remaining_state.present?
    end
  end
end
