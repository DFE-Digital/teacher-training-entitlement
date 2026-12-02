# frozen_string_literal: true

module Applications
  class Resume
    include ActiveModel::Model
    include ActiveModel::Validations
    include Validations::StatusTransitionValidation

    attr_reader :application

    validate :application_status
    validate :incompatible_course
    validate :cohort_not_in_training
    validate :cohort_exists
    validate :lead_provider_delivers_course_cohort
    validate :application_resumable

    def initialize(application:, course_cohort:, admin_user: nil)
      @application = application
      @application.admin_user = admin_user
      @course_cohort = course_cohort
      @admin_user = admin_user
    end

    def call
      return if invalid?

      # When we resume an application the course_cohort does not
      # change but we shift the training_starts_at so that the contractual
      # milestones for the application are still valid because the milestone offets
      # are calculated from the application's training_starts_at
      @application.transition_status!(Application::STARTED,
                                      training_starts_at: @course_cohort.training_starts_at)
    end

  private

    def application_status
      return if @application.deferred_status?

      add_error(:base, :application_status)
    end

    def incompatible_course
      return if @course_cohort.nil? || @course_cohort.course == @application.course

      add_error(:base, :incompatible_course_cohort)
    end

    def cohort_not_in_training
      return if @course_cohort.nil? || @course_cohort.training_live?

      add_error(:base, :cohort_not_in_training)
    end

    def application_resumable
      return if errors.any?

      validate_status_transition(
        application: @application,
        to: Application::STARTED,
        error: :not_resumable,
      )
    end

    def cohort_exists
      return if @course_cohort

      add_error(:base, :cohort_missing)
    end

    def lead_provider_delivers_course_cohort
      return if @course_cohort.nil?
      return if @course_cohort.course_cohort_providers.exists?(lead_provider: @application.lead_provider)

      add_error(:base, :lead_provider_not_delivering,
                course: @course_cohort.course.name,
                term: @course_cohort.term_identifier,
                academic_year: @course_cohort.academic_year)
    end

    def add_error(group, key, **options)
      message = I18n.t("activemodel.errors.models.applications/resume.attributes.#{group}.#{key}", **options)
      errors.add(group, message)
    end
  end
end
