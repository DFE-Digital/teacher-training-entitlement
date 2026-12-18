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

    it "clears a previous journey destination before starting a new sign-in" do
      session_data = { "after_one_login_redirect" => { journey_slug: "npd-send-eip", step_slug: "continue-to-register" } }
      allow_any_instance_of(OmniauthController).to receive(:session).and_return(session_data)

      post one_login_redirect_path

      expect(session_data).not_to have_key("after_one_login_redirect")
    end
  end
end
