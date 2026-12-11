FactoryBot.define do
  factory :cohort, class: "RegistrationPeriod" do
    registration_starts_at { 1.week.ago.to_date.beginning_of_month }
    registration_ends_at { registration_starts_at.advance(months: 2) }
    funding_cap { true }
    description { registration_starts_at.strftime("%B %Y") }
    start_year { registration_starts_at.year }

    initialize_with do
      period = RegistrationPeriod.where(start_year:).find_by("EXTRACT(MONTH FROM registration_starts_at) = ?", registration_starts_at.month)
      (period || RegistrationPeriod.new).tap { |record| record.assign_attributes(attributes) }
    end

    trait :current do
      registration_starts_at { 1.week.ago.to_date.beginning_of_month }
    end

    trait :next do
      registration_starts_at { 1.week.ago.to_date.beginning_of_month.next_year }
    end

    trait :previous do
      registration_starts_at { 1.week.ago.to_date.beginning_of_month.prev_year }
    end

    trait :with_funding_cap do
      funding_cap { true }
    end

    trait :without_funding_cap do
      funding_cap { false }
    end

    trait :has_targeted_delivery_funding do
      registration_starts_at { Date.new(2022, 4, 1) }
    end
  end
end
