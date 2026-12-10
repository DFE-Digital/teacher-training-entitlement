class RegistrationsController < PublicPagesController
  before_action :registration_closed
  before_action :run_wizard_before_show, only: :show
  before_action :redirect_to_start_if_signed_out
  before_action :redirect_to_closed_if_no_course_cohort, only: :show
  before_action :check_allowed_to_apply
  before_action :redirect_to_first_incomplete_step, only: %i[show update]
  before_action :handle_choose_institution_search, only: :update

  delegate :current_step, :next_step, to: :wizard
  helper_method :current_step, :wizard

  def show
    if route_step_slug.blank?
      wizard.prepare_for_entry!
      redirect_to step_registration_path(params[:journey_slug], current_step.step_id.to_s.dasherize) and return
    end

    wizard.execute_services(execute_point: :before_show)
  end

  def update
    unless wizard.save_current_step
      render :show and return
    end

    wizard.execute_services(execute_point: :after_update)

    if wizard.next_step_redirect_target
      redirect_to wizard.next_step_redirect_target
    elsif next_step
      redirect_to step_registration_path(params[:journey_slug], next_step.to_s.dasherize)
    else
      redirect_to root_path
    end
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

  def run_wizard_before_show
    wizard.before_show!
  end

  # A no-JavaScript institution search submits an intermediate query before the
  # applicant can choose one of the matching institutions.
  # Let the step work out whether we need to re-render the form
  # in order to display that secondary step.
  def handle_choose_institution_search
    return unless current_step.is_a?(Registrations::Steps::Shared::ChooseInstitution)
    return unless current_step.should_re_render_form?

    render :show
  end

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

  def redirect_to_first_incomplete_step
    return if route_step_slug.blank? || wizard.first_incomplete_step.nil?

    redirect_to step_registration_path(journey_slug, wizard.first_incomplete_step)
  end

  def wizard
    @wizard ||= begin
      step_params = route_step_slug ? params.slice(params[:step_slug]).transform_keys { route_step_slug } : {}

      wizard_options = {
        session:,
        current_step: route_step_slug,
        current_step_params: step_params,
        current_user:,
      }

      wizard_options.merge!(course:) if course_based_journey?

      wizard_class.new(**wizard_options)
    end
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

  def route_step_slug
    @route_step_slug ||= params[:step_slug]&.underscore&.to_sym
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
