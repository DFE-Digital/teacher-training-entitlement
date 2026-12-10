require "securerandom"

FactoryBot.define do
  factory :application do
    with_school
    teacher
    status { :pending }
    ecf_id { SecureRandom.uuid }

    transient do
      lead_provider { nil }
      course { Course.find_by(identifier: Course::IDENTIFIERS.first) || create(Course::IDENTIFIERS.first.to_sym) }
      cohort { course_cohort.registration_period }
    end

    course_cohort { course.course_cohorts.last || create(:course_cohort, course:, registration_period: cohort) }
    funding_choice { Application.funding_choices.keys.first }
    funded_place { course_cohort.registration_period.funding_cap ? FundingEligibility::FUNDED_ELIGIBILITY_RESULT.to_s == funding_eligibility.to_s : nil }

    after(:create) do |application, evaluator|
      lead_provider = evaluator.lead_provider || LeadProvider.first || create(:lead_provider)
      create(:application_lead_provider, :current, application:, lead_provider:)
    end

    trait :with_state_change do
      after(:create) do |application|
        next if application.pending_status?

        application.state_changes << create(:state_change, application.status.to_sym, application:, lead_provider: application.lead_provider)
      end
    end

    trait :with_accepted_event do
      after(:create) do |application|
        application.state_changes << create(:state_change, :accepted, application:, lead_provider: application.lead_provider)
      end
    end

    trait :for_cohort_starting_on do
      transient do
        registration_starts_at { 1.week.ago.to_date.beginning_of_month }
      end

      cohort { create(:cohort, registration_starts_at:) }
      course_cohort { create(:course_cohort, course:, registration_period: cohort) }
    end

    trait :with_school do
      transient do
        school { nil }
        school_record { school || create(:school) }
      end

      institution { school_record.institution }
    end

    trait :with_private_childcare_provider do
      transient do
        provider_record { create(:private_childcare_provider) }
      end

      institution { provider_record.institution }
    end

    trait :with_public_childcare_provider do
      transient do
        school_record { create(:school) }
      end

      institution { school_record.institution }
    end

    trait :eligible_for_funding do
      funding_eligibility { FundingEligibility::FUNDED_ELIGIBILITY_RESULT }
    end

    trait :ineligible_for_funding do
      funding_eligibility { FundingEligibility::INELIGIBLE_SETTING }
    end

    trait :eligible_for_funded_place do
      eligible_for_funding
      funded_place { course_cohort.registration_period.funding_cap ? true : nil }
    end

    trait :with_funded_place do
      eligible_for_funding
      funded_place { true }
    end

    trait :without_funded_place do
      ineligible_for_funding
      funded_place { false }
    end

    trait :previously_funded do
      funding_eligibility { FundingEligibility::PREVIOUSLY_FUNDED }

      after(:create) do |application|
        course = application.course.rebranded_alternative_courses.first
        previous_registration_starts_at = application.registration_period.registration_starts_at.prev_month
        previous_registration_starts_at = application.registration_period.registration_starts_at.next_month if previous_registration_starts_at.year < 2021

        previous_cohort = RegistrationPeriod.find_by(registration_starts_at: previous_registration_starts_at) ||
          create(
            :cohort,
            :with_funding_cap,
            registration_starts_at: previous_registration_starts_at,
          )

        if previous_cohort == application.registration_period
          registration_starts_at = application.registration_period.registration_starts_at.prev_year
          previous_cohort = create(:cohort, :with_funding_cap,
                                   start_year: registration_starts_at.year,
                                   registration_starts_at:)
        end

        create(:application, :accepted, :eligible_for_funding, :for_cohort_starting_on, teacher: application.teacher, course:, registration_starts_at: previous_cohort.registration_starts_at)
      end
    end

    trait :with_participant_id_change do
      after(:create) do |application|
        teacher = application.teacher

        create(:participant_id_change, to_participant_id: teacher.ecf_id, teacher:)
      end
    end

    trait :with_declaration do
      after(:create) do |application|
        milestone = application.course.milestones.find_or_create_by!(declaration_type: Milestone::STARTED) do |record|
          record.acceptance_window_start_offset = 0
          record.acceptance_window_end_offset = 1
        end

        declaration_date = milestone.acceptance_window_start_date_for(training_starts_at: application.training_starts_at) ||
          1.month.ago.to_date

        application.declarations << create(
          :declaration,
          :started,
          :eligible,
          application:,
          course_cohort: application.course_cohort,
          milestone:,
          declaration_date: declaration_date + 1.day,
        )
      end
    end

    trait :with_application_lead_provider do
      transient do
        old_lead_provider { nil }
      end
      after(:create) do |application, eval|
        lead_provider = eval.old_lead_provider || create(:lead_provider)
        application.application_lead_providers.create!(
          application:,
          lead_provider:,
          assigned_at: application.created_at,
        )
      end
    end

    trait :pending do
      status { Application::PENDING }
    end

    trait :rejected do
      status { Application::REJECTED }
    end

    trait :accepted do
      status { Application::ACCEPTED }
      funded_place { cohort.funding_cap ? FundingEligibility::FUNDED_ELIGIBILITY_RESULT.to_s == funding_eligibility.to_s : nil }
    end

    trait :started do
      with_declaration
      status { Application::STARTED }
    end

    trait :completed do
      started
      status { Application::COMPLETED }
      after(:create) do |application|
        application.declarations << create(:declaration, :completed, application:)
      end
    end

    trait :withdrawn do
      with_declaration
      status { Application::WITHDRAWN }

      after(:create) do |application|
        application.state_changes.create!(
          event: Application::WITHDRAWN,
          lead_provider: application.lead_provider,
          metadata: { reason: "other" },
        )
      end
    end

    trait :deferred do
      with_declaration
      status { Application::DEFERRED }

      after(:create) do |application|
        application.state_changes.create!(
          event: Application::DEFERRED,
          lead_provider: application.lead_provider,
          metadata: { reason: "other" },
        )
      end
    end
  end
end
