# frozen_string_literal: true

module Applications
  # API V2 entry point for changing a single attribute of an application.
  # Delegates to the existing provider operations without widening them.
  class ChangeAttribute
    include ActiveModel::Model
    include ActiveModel::Validations

    ATTRIBUTES = %w[funding contract].freeze

    attr_reader :application, :attribute, :funding, :term, :academic_year

    validate :supported_attribute
    validate :delegate_valid, if: -> { errors.empty? }

    def initialize(application:, attribute:, funding: nil, term: nil, academic_year: nil)
      @application = application
      @attribute = attribute.to_s
      @funding = funding
      @term = term.to_s
      @academic_year = academic_year.to_s
    end

    def call
      return false if invalid?

      delegate.call
      true
    end

  private

    def supported_attribute
      return if ATTRIBUTES.include?(attribute)

      add_error(:unsupported_attribute, attribute:, supported: ATTRIBUTES.join(", "))
    end

    def delegate_valid
      return if delegate && errors.any?
      return if delegate.valid?

      delegate.errors.messages.each_value { |messages| messages.each { |message| errors.add(:base, message) } }
    end

    def delegate
      @delegate ||= attribute == "funding" ? funded_place_service : course_cohort_service
    end

    def funded_place_service
      ChangeFundedPlace.new(application:, funded_place: funding)
    end

    def course_cohort_service
      ChangeCourseCohort.new(application:, course_cohort: select_course_cohort)
    end

    # Term-only input is resolved among the contracts the provider delivers for
    # the application's course. More than one match is ambiguous, not guessed.
    def select_course_cohort
      candidates = candidate_course_cohorts
      return candidates.first if candidates.one?

      add_error(candidates.empty? ? :contract_missing : :contract_ambiguous)
      nil
    end

    def candidate_course_cohorts
      return [] unless CourseCohort::TERM_IDENTIFIERS.key?(term.to_sym)
      return [] unless academic_year.empty? || academic_year.match?(/\A\d{4}\z/)

      scope = CourseCohort
        .joins(:course_cohort_providers)
        .where(course: application.course, term_identifier: term,
               course_cohort_providers: { lead_provider_id: application.lead_provider.id })
      scope = scope.where(academic_year: academic_year.to_i) unless academic_year.empty?
      scope.reject(&:training_started?)
    end

    def add_error(key, **options)
      errors.add(:base, I18n.t("activemodel.errors.models.applications/change_attribute.attributes.base.#{key}", **options))
    end
  end
end
