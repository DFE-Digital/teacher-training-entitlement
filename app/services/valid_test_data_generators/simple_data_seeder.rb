# frozen_string_literal: true

module ValidTestDataGenerators
  class SimpleDataSeeder
    include ActiveSupport::Testing::TimeHelpers

    COHORTS = [
      {
        description: "Autumn 2025",
        registration_starts_at: Date.new(2025, 7, 1),
        registration_ends_at: Date.new(2025, 10, 1),
        training_starts_at: Date.new(2025, 10, 1),
        academic_year: 2025,
        applications: [
          {
            name: "Carmel Hayes",
            email: "carmelhayes@live.test.co.uk",
            institution_id: 100_523,
            work_setting: Institution::STATE_FUNDED_INSTITUTION,
            funded: true,
            status: Application::COMPLETED,
          },
          {
            name: "Rubie Lowe",
            email: "rlowe@yahoo.test.co.uk",
            institution_id: 100_423,
            work_setting: Institution::STATE_FUNDED_INSTITUTION,
            funded: true,
            status: Application::COMPLETED,
          },
        ],
      },
      {
        description: "Autumn 2026",
        registration_starts_at: Date.new(2026, 7, 1),
        registration_ends_at: Date.new(2026, 12, 30),
        training_starts_at: Date.new(2027, 1, 1),
        academic_year: 2026,
        applications: [
          {
            name: "Boyd Bernhard",
            email: "boyd_bernhard@gmail.test.co.uk",
            institution_id: 101_178,
            work_setting: Institution::STATE_FUNDED_INSTITUTION,
            funded: true,
            status: Application::PENDING,
          },
          {
            name: "Dave Coaches",
            email: "dave@coaches.test.co.uk",
            institution_id: 107_422,
            work_setting: Institution::STATE_FUNDED_INSTITUTION,
            funded: true,
            status: Application::PENDING,
          },
        ],
      },
      {
        description: "Spring 2027",
        registration_starts_at: Date.new(2026, 10, 1),
        training_starts_at: Date.new(2027, 3, 1),
        academic_year: 2026,
        applications: [
          {
            name: "Renetta Balistreri",
            email: "renettabalistreri@hotmail.test.co.uk",
            institution_id: nil,
            work_setting: Institution::PRIVATE_INSTITUTION,
            funded: false,
            status: Application::PENDING,
          },
        ],

      },
      {
        description: "Autumn 2027",
        registration_starts_at: Date.new(2027, 7, 1),
        training_starts_at: Date.new(2027, 10, 1),
        academic_year: 2027,
      },
    ].freeze

    def call
      return unless Rails.env.in?(%w[development review sandbox])

      applications = []

      ActiveRecord::Base.transaction do
        create_milestones!
        create_contract_years!

        COHORTS.each.with_index(1) do |cohort_data, index|
          course_cohort = create_course_cohort!(cohort_data)
          create_course_cohort_provider!(course_cohort)
          create_delivery_partnership!
          next if cohort_data[:applications].blank?

          cohort_data[:applications].each do |application_data|
            applications << create_application!(course_cohort:, index:, **application_data)
          end
        end
      end
    end

  private

    def course
      @course ||= begin
        record = Course.find_or_initialize_by(identifier: Course::TTE_EARLY_YEARS)
        record.ecf_id ||= SecureRandom.uuid
        record.update!(
          name: "NPD excellence in reception teaching",
          short_code: "NPDEIRT",
          course_group: "reception",
        )
        record
      end
    end

    def lead_provider
      @lead_provider ||= LeadProvider.find_by_name("Ambition Institute")
    end

    def create_milestones!
      create_milestone!(
        declaration_type: Milestone::STARTED,
        acceptance_window_start_offset: 0,
        acceptance_window_end_offset: 2,
        payment_percentage: 0.6,
      )

      create_milestone!(
        declaration_type: Milestone::COMPLETED,
        acceptance_window_start_offset: 2,
        acceptance_window_end_offset: 4,
        payment_percentage: 0.4,
      )
    end

    def create_milestone!(declaration_type:, acceptance_window_start_offset:, acceptance_window_end_offset:, payment_percentage:)
      course.milestones.find_or_initialize_by(declaration_type:).tap do |milestone|
        milestone.update!(
          acceptance_window_start_offset:,
          acceptance_window_end_offset:,
          payment_percentage:,
        )
      end
    end

    def create_contract_years!
      create_contract_year!(academic_year: nil)
      COHORTS.map { |cohort_data| cohort_data[:academic_year] }.uniq.each do |academic_year|
        create_contract_year!(academic_year:)
      end
    end

    def create_contract_year!(academic_year:)
      ContractYear.find_or_initialize_by(lead_provider:, course:, academic_year:).tap do |contract_year|
        contract_year.update!(
          teacher_funding: 800,
          recruitment_target: 30,
          course_url: "https://example.test/simple-course",
          email: "simple-course@example.test",
        )
      end
    end

    def create_course_cohort!(cohort_data)
      registration_starts_at = cohort_data.fetch(:registration_starts_at)
      academic_year = cohort_data.fetch(:academic_year)
      cohort_identifier = Cohort.identifier_for(start_year: academic_year, registration_starts_at:)
      cohort = Cohort.find_or_initialize_by(identifier: cohort_identifier)
      cohort.update!(
        description: cohort_data[:description],
        registration_starts_at:,
        registration_ends_at: cohort_data[:registration_ends_at],
        funding_cap: true,
        start_year: academic_year,
      )

      CourseCohort.find_or_initialize_by(course:, cohort:).tap do |course_cohort|
        course_cohort.update!(
          academic_year: cohort.start_year,
          term_identifier: CourseCohort.school_term(cohort_data.fetch(:training_starts_at)),
          training_starts_at: cohort_data.fetch(:training_starts_at),
        )
      end
    end

    def create_delivery_partnership!
      delivery_partner.delivery_partnerships.find_or_create_by!(lead_provider:, course:)
    end

    def delivery_partner
      @delivery_partner ||= DeliveryPartner.find_or_initialize_by(name: "Delivery Partner One").tap do |record|
        record.ecf_id ||= SecureRandom.uuid
        record.save! if record.new_record? || record.changed?
      end
    end

    def create_course_cohort_provider!(course_cohort)
      LeadProvider.find_each do |lead_provider|
        provider = course_cohort.course_cohort_providers.find_or_initialize_by(lead_provider:)
        provider.update!(
          teacher_funding: 800,
          recruitment_target: 100,
        )
      end
    end

    def create_application!(course_cohort:, index:, name:, email:, institution_id:, work_setting:, funded:, status:)
      user = User.find_or_initialize_by(email:)
      user.update!(
        full_name: name,
        trn: "777000#{index}",
        date_of_birth: Date.new(1990, 1, index),
        ecf_id: SecureRandom.uuid,
        trn_lookup_status: "Found",
      )

      application = Application.find_or_initialize_by(user:, course_cohort:)
      reset_application!(application)
      application.update!(
        institution_id:,
        status: Application::PENDING,
        funding_eligibility: funded ? FundingEligibility::FUNDED_ELIGIBILITY_RESULT : FundingEligibility::INELIGIBLE_SETTING,
        funded_place: nil,
        funding_choice: funded ? "school" : "self",
        ecf_id: SecureRandom.uuid,
        registration_data: {
          "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
          "teacher_catchment_country" => "United Kingdom of Great Britain and Northern Ireland",
          "teacher_catchment_iso_country_code" => Institution::UK_COUNTRY_CODE,
          "works_in_school" => work_setting == Institution::STATE_FUNDED_INSTITUTION,
          "work_setting" => work_setting,
        },
        training_starts_at: course_cohort.training_starts_at,
      )

      application.application_lead_providers.current.where.not(lead_provider:).update_all(current: false)
      application.application_lead_providers.find_or_initialize_by(lead_provider:, current: true).tap do |assignment|
        assignment.update!(assigned_at: Time.zone.now)
      end

      if [Application::ACCEPTED, Application::COMPLETED].include?(status)
        accept_application!(application, funded:)
      end

      if [Application::STARTED, Application::COMPLETED].include?(status)
        create_declaration!(application:, declaration_type: Milestone::STARTED)
      end

      if [Application::COMPLETED].include?(status)
        create_declaration!(application:, declaration_type: Milestone::COMPLETED)
      end

      application
    end

    def reset_application!(application)
      return unless application.persisted?

      application.declarations.destroy_all
      application.state_changes.destroy_all
      application.application_events.destroy_all
      application.update_columns(status: nil, funded_place: nil)
      application.reload
    end

    def accept_application!(application, funded:)
      service = Applications::Accept.new(application:, funded_place: funded)

      call_service!(service, "accept application")
    end

    def create_declaration!(application:, declaration_type:)
      declaration_date = declaration_date(application:, declaration_type:)

      travel_to(declaration_date + 1.minute) do
        service = Declarations::Create.new(
          application:,
          declaration_type:,
          declaration_date: declaration_date.rfc3339,
          delivery_partner_id: application.course_cohort.delivery_partners.first.ecf_id,
          has_passed: declaration_type == Milestone::COMPLETED ? true : nil,
        )
        call_service!(service, "create #{declaration_type} declaration")
      end
    end

    def declaration_date(application:, declaration_type:)
      application
        .milestones
        .find_by!(declaration_type:)
        .acceptance_window_start_date_for(training_starts_at: application.training_starts_at) + 1.hour
    end

    def call_service!(service, action)
      return if service.call

      raise "#{action.humanize} failed: #{service.errors.full_messages.to_sentence}"
    end
  end
end
