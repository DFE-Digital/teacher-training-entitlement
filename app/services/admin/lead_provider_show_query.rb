module Admin
  class LeadProviderShowQuery
    def initialize(lead_provider:, cohort: nil, academic_year: nil)
      @lead_provider = lead_provider
      @search_scope = if cohort
                        { registration_period: cohort }
                      elsif academic_year
                        { academic_year: }
                      end
    end

    attr_reader :details

    def call
      applications = @lead_provider.applications
                       .includes(
                         :current_application_lead_provider,
                         :lead_provider, :teacher, :course, :registration_period,
                         course_cohort: %i[course registration_period]
                       )
                       .order(created_at: :desc)

      applications.merge!(Application.where(course_cohorts: @search_scope)) if @search_scope

      partnerships = @lead_provider.active_delivery_partnerships.joins(course: :course_cohorts)
      partnerships = partnerships.where(course_cohorts: @search_scope) if @search_scope
      delivery_partners = DeliveryPartner.where(id: partnerships.select(:delivery_partner_id))

      statements = @lead_provider.statements.order(start_date: :desc)

      if @search_scope&.fetch(:registration_period, nil)
        statements.merge!(
          Statement.joins(:course_cohorts).where(course_cohorts: @search_scope),
        )
      end

      if @search_scope&.fetch(:academic_year, nil)
        statements.merge!(
          Statement.where(academic_year: @search_scope[:academic_year]),
        )
      end

      @details = {
        applications:,
        delivery_partners:,
        statements: statements.distinct,
      }
    end
  end
end
