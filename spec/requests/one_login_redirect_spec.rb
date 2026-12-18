require "rails_helper"

RSpec.describe "One Login redirect", type: :request do
  describe "POST /one-login" do
    it "sends a started event and redirects to Teacher Auth" do
      expect(StreamAnalyticsEventToBigQueryJob).to receive(:send_event).with(
        type: :one_login_started,
        request: an_instance_of(ActionDispatch::Request),
      )

      post one_login_redirect_path

      expect(response).to redirect_to(teacher_teacher_auth_omniauth_authorize_path)
      expect(response).to have_http_status(:temporary_redirect)
    end
  end

  describe "redirecting after a successful One Login" do
    let(:journey_slug) { "npd-send-eip" }
    let(:step_slug) { "continue-to-register" }
    let(:teacher) { create(:teacher, :with_one_login_id) }
    let(:auth_response) do
      OmniAuth::AuthHash.new(
        "uid" => "urn:fdc:gov.uk:2022:#{SecureRandom.alphanumeric(43)}",
        "info" => { "email" => teacher.email },
        "credentials" => { "id_token" => "test-id-token" },
        "extra" => {
          "raw_info" => {
            "trn" => "1234567",
            "verified_name" => %w[John Doe],
            "verified_date_of_birth" => "1990-01-01",
          },
        },
      )
    end
    let(:service) { instance_double(Teachers::FindOrCreateFromTeacherAuth, call: teacher) }

    before do
      OmniAuth.config.test_mode = true
      OmniAuth.config.mock_auth[:teacher_auth] = auth_response
      Rails.application.env_config["omniauth.auth"] = auth_response
      allow(Teachers::FindOrCreateFromTeacherAuth).to receive(:new).and_return(service)
    end

    it "returns the teacher to the journey step supplied with the sign-in request" do
      post "/users/auth/teacher_auth", params: {
        after_one_login_redirect: { journey_slug:, step_slug: },
      }
      post "/users/auth/teacher_auth/callback"

      expect(response).to redirect_to(step_registration_path(journey_slug, step_slug))
    end
  end
end
