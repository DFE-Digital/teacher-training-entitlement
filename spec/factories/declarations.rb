FactoryBot.define do
  factory :declaration do
    transient do
      teacher { create(:teacher) }
      course { nil }
      course_cohort { course ? create(:course_cohort, course:) : create(:course_cohort) }
      paid_statement { nil }
      contract { nil }
    end

    application { Application.has_been_accepted.find_by(teacher:, course_cohort:) || association(:application, :accepted, teacher:, course_cohort:) }
    lead_provider { application&.lead_provider || create(:lead_provider) }
    milestone do
      (application&.course || course_cohort.course).milestones.find_or_create_by!(declaration_type:) do |record|
        record.assign_attributes(acceptance_window_start_offset: 0,
                                 acceptance_window_end_offset: 1)
      end
    end
    declaration_type { Milestone::STARTED }
    delivery_partner { create(:delivery_partner, lead_providers: { application.course_cohort => lead_provider }) }
    declaration_date do
      acceptance_window_start_date = milestone.acceptance_window_start_date_for(training_starts_at: application.training_starts_at) ||
        1.week.ago.to_date

      acceptance_window_start_date + 1.day
    end
    submitted
    ecf_id { SecureRandom.uuid }
    value do
      if application&.funded_place && milestone&.payment_percentage
        (contract&.teacher_funding || 100) * milestone.payment_percentage
      else
        0
      end
    end
    # By default all the value is contract value, with no uplift.
    contract_value { value }
    uplift_value { 0 }
    statement do
      if application && lead_provider && LeadProvider.exists?(lead_provider.id)
        Statement.current(lead_provider:, course_group: application.course.course_group).first ||
          Statement.create_current!(lead_provider:, course_group: application.course.course_group)
      else
        build(:statement)
      end
    end

    # Declarations can only be made by the lead provider delivering the
    # course cohort, so make sure the contract (course cohort provider) exists.
    after(:build) do |declaration|
      if declaration.application && declaration.lead_provider
        declaration.application.course_cohort.course_cohort_providers.find_or_create_by!(lead_provider: declaration.lead_provider)
      end
    end

    trait :submitted_or_eligible do
      state do
        if application && application.eligible_for_funding && application.funded_place
          :eligible
        else
          :submitted
        end
      end
    end

    trait :submitted do
      state { :submitted }
    end
    trait :payable do
      state { :payable }
    end

    trait :paid do
      state { :paid }
    end

    trait :ineligible do
      state { :ineligible }
    end

    trait :voided do
      state { :voided }
    end

    trait :voided_paid do
      state { :paid }

      after(:create, &:clawback!)
    end

    trait :started do
      declaration_type { :started }
    end

    trait :completed do
      declaration_type { :completed }
    end

    trait :from_ecf do
      ecf_id { SecureRandom.uuid }
    end

    trait :billable_or_voidable do
      state { (Declaration::BILLABLE_STATES + Declaration::VOIDABLE_STATES).uniq.sample }
    end

    trait :with_delivery_partner do
      delivery_partner { create(:delivery_partner, lead_providers: { application.course_cohort => lead_provider }) }
    end

    trait :with_sometimes_nil_delivery_partner do
      delivery_partner do
        if application.registration_period.start_year.between?(2021, 2023)
          [nil, create(:delivery_partner, lead_providers: { application.course_cohort => lead_provider })].sample
        else
          create(:delivery_partner, lead_providers: { application.course_cohort => lead_provider })
        end
      end
    end

    trait :with_secondary_delivery_partner do
      secondary_delivery_partner { create(:delivery_partner, lead_providers: { application.course_cohort => lead_provider }) }
    end
  end
end
