# frozen_string_literal: true

module Applications
  class ChangeCourseCohort
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :application
    attribute :course_cohort

    validates :application, presence: true
    validates :course_cohort, presence: true
    validate :accepted_application, if: -> { application }
    validate :eligible_for_changing_funded_place, if: -> { application }
    validate :incompatible_course, if: -> { application && course_cohort }
    validate :cohort_in_training, if: -> { course_cohort }
    validate :lead_provider_delivers_course_cohort, if: -> { application && course_cohort }

    def call
      return false unless valid?

      application.update!(course_cohort:)

      true
    end

  private

    def accepted_application
      return if application.accepted_status?

      errors.add(:application, :application_not_accepted)
    end

    # Make sure the application status has started the course
    def eligible_for_changing_funded_place
      return unless application.declarations.exists?

      errors.add(:application, :application_has_started_training)
    end

    def incompatible_course
      return if course_cohort.course == application.course

      add_error(:application, :incompatible_course_cohort)
    end

    def cohort_in_training
      return unless course_cohort.training_started?

      add_error(:base, :cohort_in_training)
    end

    def lead_provider_delivers_course_cohort
      return if course_cohort.course_cohort_providers.exists?(lead_provider: application.lead_provider)

      add_error(:base, :lead_provider_not_delivering,
                course: course_cohort.course.name,
                term: course_cohort.term_identifier,
                academic_year: course_cohort.academic_year)
    end

    def add_error(group, key, **options)
      message = I18n.t("activemodel.errors.models.applications/change_course_cohort.attributes.#{group}.#{key}", **options)
      errors.add(group, message)
    end
  end
end
