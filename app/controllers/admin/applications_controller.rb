module Admin
  class ApplicationsController < AdminController
    include Cohortable

    before_action :set_application, only: :show

    def index
      applications = Application
                       .includes(:current_application_lead_provider,
                                 :institution, :teacher, :lead_provider,
                                 application_lead_providers: %i[lead_provider],
                                 course_cohort: %i[course registration_period])
                       .merge(filter_scope)
                       .order("applications.created_at ASC")
      @pagy, @applications = pagy(applications)
    end

    def show; end

  private

    def set_application
      @application = Application
                       .includes(:institution, :teacher,
                                 application_lead_providers: { lead_provider: :course_cohorts },
                                 course_cohort: %i[course registration_period])
                       .find_by!(ecf_id: params[:id])
    end

    def filter_params
      params.permit %i[
        status
        cohort_id
        work_setting
      ]
    end

    def filter_scope
      filters = filter_params.except(:cohort_id, :work_setting)
      scope = Application.where(filters.compact_blank)
      scope = scope.with_work_setting(filter_params[:work_setting]) if filter_params[:work_setting].present?

      if filter_params[:cohort_id].present?
        scope.merge!(
          Application
            .joins(:course_cohort)
            .includes(course_cohort: %i[course registration_period])
            .where(course_cohorts: { cohort_id: filter_params[:cohort_id] }),
        )
      end

      if @current_academic_year
        scope.merge!(
          Application
            .joins(:course_cohort)
            .includes(course_cohort: %i[course registration_period])
            .where(course_cohorts: { academic_year: @current_academic_year }),
        )
      end

      scope
    end
  end
end
