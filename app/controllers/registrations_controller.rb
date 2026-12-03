class RegistrationsController < PublicPagesController
  helper_method :current_step, :wizard

  before_action :registration_closed
  before_action :redirect_to_start_if_signed_out
  before_action :redirect_to_closed_if_no_course_cohort, only: :show
  before_action :check_allowed_to_apply

  def show
    if params[:step_slug].blank?
      wizard.prepare_for_entry!
      redirect_to step_registration_path(params[:journey_slug], current_step.step_id.to_s.dasherize) and return
    end

    wizard.execute_services(execute_point: :before_show)
  end

  def update
    searching_for_institution = current_step.is_a?(Registrations::Steps::Shared::ChooseInstitution) &&
      current_step.institution_search.present? && current_step.step_answer.blank?
    choosing_another_institution = current_step.is_a?(Registrations::Steps::Shared::ChooseInstitution) &&
      current_step.step_answer == "other"

    if searching_for_institution || choosing_another_institution
      if current_step.institution_search.present? && current_step.institution_options.blank?
        current_step.errors.add(
          :institution_search,
          "No schools with the name #{current_step.institution_search} were found, please try again",
        )
      end

      current_step.step_answer = nil if current_step.step_answer == "other"
      render :show, status: :unprocessable_entity and return
    end

    unless wizard.save_current_step
      render :show and return
    end

    wizard.execute_services(execute_point: :after_update)

    next_step = wizard.next_step
    next_path = step_registration_path(params[:journey_slug], next_step.to_s.dasherize) if next_step
    redirect_to current_step&.redirect_target || next_path || root_path
  end

  def development_login
    return unless Rails.env.development? || Rails.env.review?

    session.delete(:registrations)

    user = User.find_by!(email: params[:user_email])
    session["user_id"] = user.id
    sign_in(user)

    redirect_to step_registration_path(params[:journey_slug], params[:step])
  end

private

  def redirect_to_start_if_signed_out
    return if current_user.present? || !wizard.step_requires_authentication?

    redirect_to root_path
  end

  def redirect_to_closed_if_no_course_cohort
    # TODO: No longer needed?  return unless current_step.slug.to_s == "course-start-date"
    return if CourseCohort.registerable.exists?

    redirect_to registration_closed_path
  end

  def registration_closed
    return unless Feature.registration_closed?(current_user)

    redirect_to registration_closed_path
  end

  def check_allowed_to_apply
    return unless current_user
    # TODO: No longer needed? return if current_step.slug.to_s.in?(%w[registration-submitted share-provider])
    return if current_user.allowed_to_apply?

    application = current_user.applications.last
    flash[:alert] = {
      title: "Application already registered",
      message: "You have already made an application for #{application.course.name}",
    }

    redirect_to application_path(application.ecf_id)
  end

  def wizard
    @wizard ||= begin
      route_step_slug = params[:step_slug]
      step_slug = route_step_slug&.underscore&.to_sym
      step_params = {}
      if step_slug
        step_params[step_slug] = params[route_step_slug]&.to_unsafe_h || {}
      end

      wizard_options = {
        session:,
        current_step: step_slug,
        current_step_params: step_params,
        current_user:,
      }

      wizard_options.merge!(course:) if course_based_journey?

      wizard_class.new(**wizard_options)
    end
  end

  def current_step
    wizard.current_step
  end

  def wizard_class
    @wizard = begin
      raise ActiveRecord::RecordNotFound, "Registration journey #{journey_slug} not found" unless WIZARD_COURSE_MAP[journey_slug]

      WIZARD_COURSE_MAP[journey_slug]
    end
  end

  def journey_slug
    @journey_slug ||= params[:journey_slug]
  end

  def course
    @course ||= Course.where(identifier: journey_slug).first
  end

  def course_based_journey?
    @course_based_journey ||= course.present?
  end

  WIZARD_COURSE_MAP = if Rails.env.review? || Rails.env.development? || Rails.env.test?
                        {
                          Course::TTE_EARLY_YEARS => Registrations::Journeys::CommonCourseWizard,
                          Course::SEND_INCLUSIVE_TEACHERS => Registrations::Journeys::CommonCourseWizard,
                          Course::SEND_INCLUSIVE_LEADERS => Registrations::Journeys::CommonCourseWizard,
                          "reception" => Registrations::Journeys::ExcellenceInReceptionWizard, # the old/live journey
                          "course-selection" => Registrations::Journeys::CourseSelectionWizard,
                        }.freeze
                      else
                        {
                          "reception" => Registrations::Journeys::ExcellenceInReceptionWizard, # the old/live journey
                        }.freeze
                      end
end
