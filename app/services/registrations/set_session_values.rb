module Registrations
  # Writes configured values to the Rails session when a wizard executes this service.
  # Configure it on a step like this:
  #
  #   services: [
  #     {
  #       class_name: Registrations::SetSessionValues,
  #       execute_point: :before_show,
  #       after_one_login_redirect: ->(wizard) {
  #         { journey_slug: wizard.journey_slug, step_slug: "continue-to-register" }
  #       },
  #     },
  #   ]
  #
  # Each service option besides `class_name` and `execute_point` becomes a session
  # key. Values can be static or lambdas that receive the wizard; nested hash keys
  # are stringified before they are stored.
  class SetSessionValues
    def initialize(wizard:, **session_values)
      @wizard = wizard
      @session_values = session_values
    end

    # Evaluate configured lambdas and write all configured values to the session.
    def call
      session_values.each do |key, value|
        value = value.call(wizard) if value.respond_to?(:call)
        value = value.deep_stringify_keys if value.respond_to?(:deep_stringify_keys)

        wizard.session[key.to_s] = value
      end
    end

  private

    attr_reader :wizard, :session_values
  end
end
