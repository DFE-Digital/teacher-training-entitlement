module Registrations
  class BaseJourneyWizard
    module StepConfiguration
      # Add the step configuration DSL to each wizard class that includes it.
      def self.included(base)
        base.extend(ClassMethods)
      end

      module ClassMethods
        # Store configuration for a step, keyed by its graph ID.
        def configure_step(step_id, **configuration)
          step_configurations[step_id.to_sym] = configuration
        end

        # Return this wizard class's step configuration, creating it on demand.
        def step_configurations
          @step_configurations ||= {}
        end
      end

      # Return step configuration with callable values evaluated for this wizard.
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

    attr_reader :course, :current_teacher, :session

    # Set up DfE Wizard with registration session state, course, teacher and current request data.
    def initialize(session:, course: nil, current_step: nil, current_step_params: {}, current_teacher: nil)
      @session = session
      @course = course
      @current_teacher = current_teacher
      @shared_wizards = []
      repository = DfE::Wizard::Repository::Session.new(session:, key: :registrations)
      super(
        state_store: JourneyStateStore.new(repository:),
        current_step: current_step&.to_s&.underscore&.to_sym,
        current_step_params:,
      )
    end

    # Use the course identifier as the journey slug unless a journey overrides it.
    def journey_slug
      course&.identifier
    end

    # Return the current step's authentication requirement, defaulting to required.
    # Not all steps in the wizard require the user to be logged in
    # Steps inheriting from Shared::Step can opt in to this, or custom steps
    # can optionally define it. If not defined, then it defaults to required.
    def step_requires_authentication?
      return true unless current_step.respond_to?(:requires_authentication?)

      current_step.requires_authentication?
    end

    # When someone starts a journey from its root, clear answers from an earlier
    # attempt so stale selections do not affect the new run. A journey entered
    # from the shared course-selection flow may still need context chosen there:
    # for example, SEND journeys use `self_funded` to decide which route to take.
    # Keep those explicitly listed in #state_keys_to_preserve_on_entry and clear
    # every other stored answer.
    def prepare_for_entry!
      preserved_state = state_store.read.slice(*state_keys_to_preserve_on_entry)

      state_store.clear
      state_store.write(preserved_state) if preserved_state.present?
    end

    # Clear a configured shared step's saved answer before displaying it again.
    def before_show!
      step = current_step
      return unless step.is_a?(Steps::Shared::Step) && step.clear_answer_before_show && step.answer_key.present?

      clear_state_keys([step.answer_key])
      step.step_answer = nil
    end

    # Save and validate the current step, then clear dependent answers if its answer changed.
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

    # Build URLs for steps under this wizard's registrations journey path.
    def route_strategy
      DfE::Wizard::RouteStrategy::DynamicRoutes.new(
        state_store:,
        path_builder: ->(step_id, _state, _helpers, _options) { "/registrations/#{journey_slug}/#{step_id.to_s.dasherize}" },
      )
    end

    # Return the current DfE Wizard step with shared configuration applied.
    def current_step
      step(current_step_name)
    end

    # Hyrdate a step by its graph ID, including steps that are not currently being
    # shown. For example, the check-answers component uses this to find the step
    # that owns each saved answer so it can display the configured label and
    # format the value. Shared steps get their configuration here as well as in
    # #current_step, including configuration supplied by a composed wizard; this
    # ensures callers always receive a fully configured step object.
    def step(step_id)
      super.tap do |step|
        configure_step(step) if step.is_a?(Steps::Shared::Step)
      end
    end

    # Get permitted request values and discard the shared-only answer key for ordinary steps.
    # Used by DfE::Wizard internal code. We remove the :step_answer param if required.
    def current_step_params
      params = super
      step_class = find_step(current_step_name)
      return params.except(:step_answer, "step_answer") unless step_class <= Steps::Shared::Step

      params
    end

    # DfE Wizard uses this method to restore a step's attributes from the state
    # store when the step is displayed again. Shared steps submit through the
    # same `step_answer` field, but serialize that value under their configured
    # answer key (for example, `work_setting`) so the journey state uses
    # meaningful keys. Map that value back to `step_answer` here so the shared
    # step can show its saved selection; ordinary step classes keep DfE Wizard's
    # default restoration behavior.
    def raw_step_data(step_id)
      step_class = find_step(step_id)
      return super unless step_class <= Steps::Shared::Step

      answer_key = find_step_configuration(step_id)&.dig(:answer_key).to_s
      stored_state = state_store.read
      return {} unless answer_key.present? && stored_state.key?(answer_key)

      { "step_answer" => stored_state[answer_key] }
    end

    # Run the services configured for the current step at the requested lifecycle point.
    def execute_services(execute_point:)
      service_config = find_step_configuration(current_step_name)&.dig(:services) || []
      service_config.select { |c| c[:execute_point] == execute_point }&.each do |config|
        service_class = config[:class_name]
        service_class = service_class.call(self) if service_class.is_a?(Proc)
        service_options = config.except(:class_name, :execute_point)
        service_class.new(wizard: self, **service_options).call
      end
    end

    # Apply configured attributes to a shared step and fail if its configuration is missing.
    def configure_step(step)
      config = find_step_configuration(step.step_id)
      if step.is_a?(Steps::Shared::Step) && config.nil?
        raise ArgumentError, "Missing configuration for shared step `#{step.step_id}'"
      end

      step.assign_attributes(config || {})
    end

    # Find the first invalid step before the current one, or return nil when the path is valid.
    def first_incomplete_step
      @first_incomplete_step ||= begin
        return if valid_path_to_current_step?

        previous_steps = flow_path(current_step.step_id).take_while { |step_id| step_id != current_step.step_id }
        previous_steps.find { |step_id| !valid?(step_id) }&.to_s&.dasherize
      end
    end

    def next_step_redirect_target
      return nil unless current_step.is_a?(Registrations::Steps::Shared::Step)

      current_step.redirect_target
    end

  protected

    # List state-store keys that should survive #prepare_for_entry! in a wizard subclass.
    def state_keys_to_preserve_on_entry
      []
    end

    # Add a composed wizard's steps and configuration to this wizard's graph.
    def add_shared_wizard(shared_wizard)
      @shared_wizards << shared_wizard

      shared_wizard.add_to_graph
    end

  private

    # Resolve local step configuration first, then fall back to a composed wizard's configuration.
    def find_step_configuration(step_name)
      step_configurations[step_name] ||
        @shared_wizards.filter_map { |wizard| wizard.step_configurations[step_name] }.first
    end

    # Remove selected keys from the state store while keeping all other answers.
    def clear_state_keys(keys)
      remaining_state = state_store.read.except(*keys.map(&:to_s))

      state_store.clear
      state_store.write(remaining_state) if remaining_state.present?
    end
  end
end
