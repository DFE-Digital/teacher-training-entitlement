module APITests
  class StartedDeclaration
    include CallAPI
    include Rails.application.routes.url_helpers

    def initialize(application: nil, delivery_partner: nil, no_delivery_partner: false)
      @application = application
      @delivery_partner = delivery_partner
      @no_delivery_partner = no_delivery_partner
    end

    def call
      if application.nil?
        raise "[StartedDeclaration] Could not find an accepted application"
      end

      body = {
        data:
        {
          attributes: {
            delivery_partner_id:,
            declaration_date:,
          },
        },
      }.to_json

      path = declaration_api_v1_application_path(application.ecf_id, declaration_type: Milestone::STARTED)

      api_post(lead_provider: application.lead_provider, path:, body:, with_server_date: declaration_date)
    end

  private

    def declaration_date
      milestone = application.milestones.find_by(declaration_type: :started)
      milestone.acceptance_window_start_date_for(training_starts_at: application.training_starts_at).in_time_zone("UTC").iso8601
    end

    def delivery_partner_id
      return if @no_delivery_partner

      @delivery_partner&.ecf_id || available_delivery_partners.first.ecf_id
    end

    def available_delivery_partners
      application.lead_provider.delivery_partners_for_course_cohort(course_cohort: application.course_cohort)
    end

    def application
      @application ||= Application
        .accepted_status
        .joins(:course)
        .where(courses: { identifier: Course::IDENTIFIERS })
        .last
    end
  end
end
