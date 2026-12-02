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
    validate :course_cohort_selected, if: -> { errors.empty? && attribute == "contract" }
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

      return true if delegate.call

      delegate.errors.messages.each_value { |messages| messages.each { |message| errors.add(:base, message) } }
      false
    end

  private

    def supported_attribute
      return if ATTRIBUTES.include?(attribute)

      add_error(:unsupported_attribute, attribute:, supported: ATTRIBUTES.join(", "))
    end

    # Explicit selection step: resolve the contract before building the delegate.
    def course_cohort_selected
      return if course_cohort

      add_error(:contract_missing)
    end

    # The delegate is built once; its errors are copied onto this service.
    def delegate_valid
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
      ChangeCourseCohort.new(application:, course_cohort:)
    end

    def course_cohort
      return @course_cohort if defined?(@course_cohort)

      @course_cohort = find_course_cohort
    end

    # (course, term_identifier, academic_year) is unique. Invalid term or year
    # resolves to nil, reported as a missing contract.
    def find_course_cohort
      return unless CourseCohort::TERM_IDENTIFIERS.key?(term.to_sym)
      return unless academic_year.match?(/\A\d{4}\z/)

      CourseCohort.find_by(course: application.course, term_identifier: term, academic_year: academic_year.to_i)
    end

    def add_error(key, **options)
      errors.add(:base, I18n.t("activemodel.errors.models.applications/change_attribute.attributes.base.#{key}", **options))
    end
  end
end
