module API
  module V2
    # Resolves the requesting provider's assignment for the application in
    # `params[:id]`. Providers that were never assigned get a 404 (via `first!`);
    # former providers get a 403 from `ensure_current_provider`.
    module CurrentAssignment
    private

      def ensure_current_provider
        raise API::BaseController::ForbiddenError unless current_assignment.current?
      end

      def current_assignment
        @current_assignment ||= current_lead_provider
          .application_lead_providers
          .includes(application: [:user, :institution, { course_cohort: %i[course cohort] }])
          .where(application: { ecf_id: params[:id] })
          .order(current: :desc, updated_at: :desc, id: :desc)
          .first!
      end
    end
  end
end
