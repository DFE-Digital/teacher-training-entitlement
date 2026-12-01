FactoryBot.define do
  factory :institution do
    sequence(:name) { |n| "Institution #{n}" }
    sequence(:institution_reference_number) { |n| sprintf("IRN%08d", n) }
    alpha3_country_code { Institution::UK_COUNTRY_CODE }
    subdivision_code { Institution::ENGLAND_SUBDIVISION_CODE }
    institution_type { Institution::STATE_FUNDED }
    open { true }

    trait :not_in_england do
      alpha3_country_code { nil }
      subdivision_code { nil }
    end

    trait :closed do
      open { false }
    end

    trait :in_wales do
      subdivision_code { Institution::WALES_SUBDIVISION_CODE }
    end

    trait :ineligible_establishment_type do
      institution_type { Institution::OTHER }
    end

    trait :for_school do
      institution_type { Institution::STATE_FUNDED }
    end

    trait :ineligible_school do
      alpha3_country_code { nil }
      subdivision_code { nil }
    end

    trait :for_private_childcare_provider do
      institution_type { Institution::PRIVATE_CHILDCARE_PROVIDER }
    end

    trait :for_local_authority do
      institution_type { Institution::LOCAL_AUTHORITY }
    end

    trait :with_address do
      address_1 { Faker::Address.building_number }
      address_2 { Faker::Address.street_address }
      address_3 { Faker::Address.community }
      town { "town" }
      county { "county" }
      postcode { Faker::Address.postcode }
    end
  end
end
