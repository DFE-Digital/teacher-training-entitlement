module API
  module V2
    class ApplicationsController < BaseController
      include Includes
      include Filters
      include Sorting
      include Pagination

      REQUEST_TYPE = "application".freeze

      allowed_includes "teacher", "contract", "outcome", "surveys", "expected_declarations"
      allowed_filters :course, :term, :academic_year, :funding_eligible, :funding_uplift,
                      :teacher_trn, :teacher_ecf_id, :email, :updated_since
      allowed_sorts(*Applications::Query::SORT_FIELDS, default: "updated_at")

      single_resource_actions :show, :accept, :reject, :defer, :resume, :withdraw, :revert_to_pending, :change

      before_action :requested_includes
      before_action :resource_attributes, only: %i[accept reject defer resume withdraw revert_to_pending change]
      before_action :ensure_current_provider, only: %i[accept reject defer resume withdraw revert_to_pending change]
      before_action :requested_sort, :page_size, only: :index

      def index
        query = applications_query
        assignments = paginate(query.application_lead_providers, keys: query.sort_keys)

        render_document(
          ApplicationSerializer.new(
            presenters(assignments),
            include: requested_includes,
            links: pagination_links,
          ).serializable_hash,
        )
      end

      def show
        assignment = applications_query.application_lead_provider(ecf_id: params[:id])

        render_document(
          ApplicationSerializer.new(presenters([assignment]).first, include: requested_includes).serializable_hash,
        )
      end

      def accept
        perform ::Applications::Accept.new(application: current_assignment.application, funded_place:)
      end

      def reject
        perform ::Applications::Reject.new(application: current_assignment.application, reason:)
      end

      def defer
        perform ::Applications::Defer.new(application: current_assignment.application, reason:)
      end

      def resume
        perform ::Applications::Resume.new(application: current_assignment.application, course_cohort: resumable_course_cohort)
      end

      def withdraw
        perform ::Applications::Withdraw.new(application: current_assignment.application, reason:)
      end

      def revert_to_pending
        perform ::Applications::RevertToPending.new(application: current_assignment.application, reason:, reason_required: true)
      end

      def change
        perform ::Applications::ChangeAttribute.new(
          application: current_assignment.application,
          attribute: params[:attribute],
          funding: funded_place,
          term: resource_attributes[:term],
          academic_year: resource_attributes[:academic_year],
        )
      end

    private

      # (course, term, academic_year) is unique. Malformed term/year yields nil,
      # which the service reports as a missing course cohort.
      def resumable_course_cohort
        term = resource_attributes[:term].to_s
        year = resource_attributes[:academic_year].to_s
        return unless CourseCohort::TERM_IDENTIFIERS.key?(term.to_sym) && year.match?(/\A\d{4}\z/)

        CourseCohort.find_by(course: current_assignment.application.course, term_identifier: term, academic_year: year.to_i)
      end

      # Providers that were never assigned get a 404; former providers get a 403.
      def ensure_current_provider
        raise ForbiddenError unless current_assignment.current?
      end

      def current_assignment
        @current_assignment ||= current_lead_provider
          .application_lead_providers
          .includes(
            application: [:user,
                          :institution,
                          { course_cohort: %i[course cohort] }],
          )
          .where(application: { ecf_id: params[:id] })
          .order(current: :desc, updated_at: :desc, id: :desc)
          .first!
      end

      def funded_place
        funding = resource_attributes[:funding]
        funding[:confirmed] if funding.is_a?(ActionController::Parameters)
      end

      def reason
        resource_attributes[:status_reason]
      end

      def applications_query
        return Applications::Query.new(lead_provider: current_lead_provider) unless action_name == "index"

        Applications::Query.new(lead_provider: current_lead_provider, filters:, sort: requested_sort)
      end

      def presenters(assignments)
        outcomes = Applications::OutcomesQuery.new(
          lead_provider: current_lead_provider,
          application_ids: assignments.map(&:application_id),
        ).call

        assignments.map { |assignment| ApplicationPresenter.new(assignment, outcome: outcomes[assignment.application_id]) }
      end

      def filters
        {
          course: list_filter(:course),
          term: list_filter(:term, allowed: CourseCohort::TERM_IDENTIFIERS.keys.map(&:to_s)),
          academic_year: list_filter(:academic_year, format: /\A\d{4}\z/),
          funding_eligible: boolean_filter(:funding_eligible),
          funding_uplift: boolean_filter(:funding_uplift),
          teacher_trn: list_filter(:teacher_trn, format: TRN_FORMAT),
          teacher_ecf_id: list_filter(:teacher_ecf_id, format: UUID_FORMAT),
          email: list_filter(:email, format: EMAIL_FORMAT),
          updated_since: time_filter(:updated_since),
        }
      end
    end
  end
end
