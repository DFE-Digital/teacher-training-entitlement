# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Omniauth callbacks", type: :request do
  describe "callback for teacher_auth" do
    before do
      OmniAuth.config.test_mode = true
    end

    describe "POST /users/auth/teacher_auth/callback" do
      let(:make_request) { post "/users/auth/teacher_auth/callback" }

      let(:uid) { "urn:fdc:gov.uk:2022:#{SecureRandom.alphanumeric(43)}" }
      let(:mock_auth) do
        OmniAuth::AuthHash.new(
          "uid" => uid,
          "info" => {
            "email" => "user@example.com",
          },
          "credentials" => {
            "id_token" => "test-id-token",
          },
          "extra" => {
            "raw_info" => {
              "trn" => "1234567",
              "verified_name" => %w[John Doe],
              "verified_date_of_birth" => "1990-01-01",
            },
          },
        )
      end

      before do
        OmniAuth.config.mock_auth[:teacher_auth] = mock_auth
        Rails.application.env_config["omniauth.auth"] = OmniAuth.config.mock_auth[:teacher_auth]
      end

      context "when omniauth callback is successful" do
        let(:teacher) { create(:teacher, :with_one_login_id) }
        let(:service) { instance_double(Teachers::FindOrCreateFromTeacherAuth, call: teacher) }

        before do
          allow(Teachers::FindOrCreateFromTeacherAuth).to receive(:new).and_return(service)
        end

        it "calls Teachers::FindOrCreateFromTeacherAuth to find or create a teacher" do
          expect(Teachers::FindOrCreateFromTeacherAuth).to receive(:new).with(
            provider_data: mock_auth,
            feature_flag_id: nil,
          )
          make_request
        end

        it "signs in the teacher and redirects" do
          expect(StreamAnalyticsEventToBigQueryJob).to receive(:send_event).with(
            type: :one_login_completed,
            request: an_instance_of(ActionDispatch::Request),
            user: teacher,
          )

          make_request
          expect(response).to redirect_to(registration_wizard_show_path("course-start-date"))
        end

        it "returns the teacher to the journey step saved in the session" do
          journey_slug = "npd-send-eip"
          session_data = {
            "after_one_login_redirect" => {
              "journey_slug" => journey_slug,
              "step_slug" => "continue-to-register",
            },
          }
          allow_any_instance_of(OmniauthController).to receive(:session).and_return(session_data)

          make_request

          expect(response).to redirect_to(step_registration_path(journey_slug, "continue-to-register"))
          expect(session_data).not_to have_key("after_one_login_redirect")
        end

        context "when the sign-in request asks to sign up for email updates" do
          before do
            post "/users/auth/teacher_auth", params: { request_email_updates: "true" }
          end

          it "redirects to the email updates form after signing in" do
            make_request
            expect(response).to redirect_to(new_email_update_path)
          end
        end

        context "when registration is not open for any course cohort" do
          before do
            create(:"tte-early-years")
            Cohort.update_all(registration_starts_at: nil, registration_ends_at: nil)
          end

          it "redirects to the registration closed page" do
            make_request
            follow_redirect!

            expect(response).to redirect_to(registration_wizard_show_path(:closed))
          end
        end

        context "when teacher has applications" do
          before do
            create(:application, teacher: teacher)
          end

          it "redirects to teacher registrations path" do
            make_request
            expect(response).to redirect_to(registration_wizard_show_path("course-start-date"))
          end
        end
      end

      context "when the service raises an error" do
        before do
          allow(Teachers::FindOrCreateFromTeacherAuth).to receive(:new).and_raise(StandardError, "Something went wrong")
        end

        it "sends a failed event" do
          expect(StreamAnalyticsEventToBigQueryJob).to receive(:send_event).with(
            type: :one_login_failed,
            request: an_instance_of(ActionDispatch::Request),
            data: { error_type: "callback_error" },
          )

          make_request
        end

        it "redirects to the failed sign in path" do
          make_request
          expect(response).to redirect_to(registration_wizard_show_path(:start))
        end

        it "sets an error flash message" do
          make_request
          expect(flash[:error]).to include("There was an error")
        end
      end
    end
  end
end
