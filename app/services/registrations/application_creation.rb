module Registrations
  class ApplicationCreation
    def initialize(wizard:)
      @wizard = wizard
      @teacher = wizard.current_teacher
      wizard_data = wizard.data
      @store_data = wizard_data.fetch(:steps, {}).values.reduce({}, :merge).merge(wizard_data.except(:steps)).stringify_keys
    end

    def call
      ActiveRecord::Base.transaction do
        application = @teacher.applications.create!(
          course_cohort:,
          email: @teacher.email,
          application_lead_providers: [
            ApplicationLeadProvider.new(
              current: true,
              lead_provider_id: @store_data["lead_provider_id"],
              assigned_at: Time.zone.now,
            ),
          ],
          institution:,
          uplift_eligible: course_cohort.course.uplift_institution?(institution),
          funding_eligibility: @store_data["funding_eligibility_result"],
          funding_choice: funded? ? nil : @store_data["funding"],
          registration_data:,
          status: Application::PENDING,
        )

        @wizard.state_store.write(application_ecf_id: application.ecf_id)
        Emails::SendApplicationSubmissionEmailJob.perform_later(application:)
      end
    end

  private

    def registration_data
      @store_data.except("generated_confirmation_code", "current_teacher",
                         "current_teacher_id", "funding_eligibility_result",
                         "check_your_answers_and_submit",
                         "_display_values")
    end

    def course_cohort
      @course_cohort ||= CourseCohort.find_by(ecf_id: @store_data["course_cohort_ecf_id"])
    end

    def inside_catchment?
      @store_data["teacher_catchment"] == Institution::ENGLAND_SUBDIVISION_CODE
    end

    def institution
      return nil unless inside_catchment? && @store_data["institution_id"].present?

      @institution ||= Institution.find(@store_data["institution_id"])
    end

    def funded?
      @store_data["funding_eligibility_result"] == "funded"
    end
  end
end
