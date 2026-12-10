require "rails_helper"

RSpec.describe RequestTrnJob, type: :job do
  describe "#perform" do
    let(:trn_request) { create(:trn_request, refresh_token: "old-token", refresh_token_updated_at: 1.day.ago) }
    let(:teacher) { trn_request.teacher }
    let(:refresh_service) { instance_double(TeacherAuth::RefreshToken) }
    let(:activate_service) { instance_double(TeacherAuth::ActivateTrn) }

    def stub_trn_services(trn: nil, refresh_fails: false)
      allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
      allow(refresh_service).to receive(:call).and_return(
        refresh_fails ? nil : { access_token: "new-access-token", refresh_token: "new-refresh-token" },
      )
      allow(TeacherAuth::ActivateTrn).to receive(:new).and_return(activate_service)
      allow(activate_service).to receive(:call).and_return(trn ? { trn: trn } : nil)
    end

    context "when TRN is returned immediately" do
      before { stub_trn_services(trn: "1234567") }

      it "updates teacher with TRN, completes the request, and clears the refresh token" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to eq("1234567")
          expect(trn_request.reload).to have_attributes(
            activation_requested_at: Time.current,
            completed_at: Time.current,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
        end
      end

      it "accepts a Teacher argument for already-queued jobs" do
        described_class.perform_now(teacher)

        expect(teacher.reload.trn).to eq("1234567")
        expect(trn_request.reload).to be_completed
      end
    end

    context "when TRN is pending" do
      before { stub_trn_services(trn: nil) }

      it "updates refresh token and sets activation_requested_at" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to be_nil
          expect(trn_request.reload).to have_attributes(
            refresh_token: "new-refresh-token",
            refresh_token_updated_at: Time.current,
            activation_requested_at: Time.current,
            completed_at: nil,
          )
        end
      end
    end

    context "when the TRN request is already completed" do
      let(:trn_request) { create(:trn_request, :completed, refresh_token: "token") }

      it "does not call refresh service" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when the TRN request has no refresh_token" do
      let(:trn_request) { create(:trn_request, :without_refresh_token) }

      it "does not call refresh service" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when activation was already requested" do
      let(:requested_at) { 1.hour.ago.change(usec: 0) }
      let(:trn_request) { create(:trn_request, refresh_token: "token", activation_requested_at: requested_at) }

      before { stub_trn_services(trn: "1234567") }

      it "checks again, updates TRN, completes the request, and keeps original activation_requested_at" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to eq("1234567")
          expect(trn_request.reload).to have_attributes(
            activation_requested_at: requested_at,
            completed_at: Time.current,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
        end
      end
    end

    context "when refresh token fails" do
      before { stub_trn_services(refresh_fails: true) }

      it "raises RefreshTokenError" do
        expect { described_class.new.perform(trn_request) }.to raise_error(RequestTrnJob::RefreshTokenError)
        expect(trn_request.reload.activation_requested_at).to be_nil
      end
    end

    context "when the token is invalid" do
      before do
        allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
        allow(refresh_service).to receive(:call).and_return(:invalid_token)
      end

      it "clears the TrnRequest's auth tokens" do
        described_class.perform_now(trn_request)
        expect(trn_request.reload).to have_attributes(refresh_token: nil, refresh_token_updated_at: nil)
      end

      it "does not raise an error" do
        expect { described_class.perform_now(trn_request) }.not_to raise_error
      end
    end

    context "when activate TRN returns nil" do
      before { stub_trn_services(trn: nil) }

      it "updates refresh token without setting TRN" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to be_nil
          expect(trn_request.reload).to have_attributes(
            refresh_token: "new-refresh-token",
            activation_requested_at: Time.current,
            completed_at: nil,
          )
        end
      end
    end
  end
end
