module Registrations
  class CheckAnswersComponent < BaseComponent
    HIDDEN_STATE_KEYS = %w[completed completed_at _display_values].freeze
    DISPLAY_VALUES_KEY = "_display_values".freeze

    attr_reader :wizard_step

    def initialize(wizard_step:)
      @wizard_step = wizard_step
    end

    def journey_slug
      wizard_step.wizard.journey_slug
    end

    def course
      wizard_step.wizard.course
    end

    def self_funded?
      captured_values["self_funded"] == "true"
    end

    def captured_values
      @captured_values ||= begin
        data = wizard_step.wizard.data
        data.fetch(:steps, {}).values.reduce({}, :merge).merge(data.except(:steps)).with_indifferent_access.reject do |key, value|
          value.blank? || key.to_s.in?(HIDDEN_STATE_KEYS)
        end
      end
    end

    def captured_display_values
      wizard_step.wizard.data.with_indifferent_access[DISPLAY_VALUES_KEY] || {}
    end

    def answer_rows
      @answer_rows ||= captured_values.filter_map do |key, value|
        step_id, = wizard_step.wizard.steps_processor.step_definitions.find do |id, _step_class|
          step = wizard_step.wizard.step(id)
          answer_keys_for(step).include?(key.to_s)
        end
        next unless step_id

        step = wizard_step.wizard.step(step_id)
        next unless display_on_check_answers?(step)

        [key, value, step]
      end
    end

    def answer_label(key:, step_definition:)
      step_definition.answer_display_name.presence || key.to_s.humanize
    end

    def display_value(step_definition:, value:)
      case value
      when Array
        helpers.safe_join(value.map { |item| helpers.tag.div(step_answer_value(step_definition:, value: item)) })
      when Hash
        helpers.safe_join(value.map { |nested_key, nested_value| helpers.tag.div("#{nested_key.to_s.humanize}: #{nested_value}") })
      else
        step_answer_value(step_definition:, value:).to_s
      end
    end

    def change_path(step_definition)
      helpers.step_registration_path(wizard_step.wizard.journey_slug, step_definition.step_id.to_s.dasherize)
    end

  private

    def step_answer_value(step_definition:, value:)
      saved_display_value(step_definition:, value:) ||
        option_display_value(step_definition:, value:) ||
        step_display_value(step_definition:, value:) || value
    end

    def step_display_value(step_definition:, value:)
      return unless step_definition.respond_to?(:display_answer_value)

      step_definition.display_answer_value(value:)
    end

    def saved_display_value(step_definition:, value:)
      answer_key = step_answer_key(step_definition)
      return unless answer_key

      values_for_answer = captured_display_values[answer_key] || {}
      values_for_answer[value.to_s]
    end

    def option_display_value(step_definition:, value:)
      return unless step_definition.answers

      option = step_definition.answers.find do |answer|
        answer.with_indifferent_access["value"].to_s == value.to_s
      end
      option&.with_indifferent_access&.[]("name")
    end

    def answer_keys_for(step)
      return [] if step.answer_key.blank?

      [step.answer_key.to_s]
    end

    def step_answer_key(step)
      step.answer_key.presence&.to_s
    end

    def display_on_check_answers?(step)
      step.display_on_check_answers != false
    end
  end
end
