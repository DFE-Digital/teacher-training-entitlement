FactoryBot.define do
  factory :trn_request do
    association :teacher, :with_one_login_id, trn: nil
    one_login_subject { teacher&.one_login_id.presence || "urn:fdc:gov.uk:2022:#{SecureRandom.alphanumeric(43)}" }
    refresh_token { "test-refresh-token" }
    refresh_token_updated_at { Time.current }

    trait :activation_requested do
      activation_requested_at { 1.day.ago }
    end

    trait :completed do
      completed_at { 1.hour.ago }
      refresh_token { nil }
      refresh_token_updated_at { nil }
    end

    trait :without_refresh_token do
      refresh_token { nil }
      refresh_token_updated_at { nil }
    end
  end
end
