require "rails_helper"

RSpec.describe RefreshTeacherTokenJob, type: :job do
  describe "#perform" do
    let(:trn_request) { create(:trn_request, refresh_token: "old-token", refresh_token_updated_at: 8.days.ago) }

    context "when refresh is successful" do
      let(:refresh_service) { instance_double(TeacherAuth::RefreshToken) }

      before do
        allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
        allow(refresh_service).to receive(:call).and_return(
          access_token: "new-access-token",
          refresh_token: "new-refresh-token",
        )
      end

      it "updates the TrnRequest's refresh_token" do
        described_class.perform_now(trn_request)
        expect(trn_request.reload.refresh_token).to eq("new-refresh-token")
      end

      it "updates refresh_token_updated_at" do
        freeze_time do
          described_class.perform_now(trn_request)
          expect(trn_request.reload.refresh_token_updated_at).to eq(Time.current)
        end
      end

      it "accepts a Teacher argument for already-queued jobs" do
        described_class.perform_now(trn_request.teacher)
        expect(trn_request.reload.refresh_token).to eq("new-refresh-token")
      end
    end

    context "when the TRN request is already completed" do
      let(:trn_request) { create(:trn_request, :completed, refresh_token: "token") }

      it "does nothing" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when the TRN request has no refresh_token" do
      let(:trn_request) { create(:trn_request, :without_refresh_token) }

      it "does nothing" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when activation was already requested" do
      let(:trn_request) { create(:trn_request, :activation_requested, refresh_token: "token") }

      it "does nothing" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when refresh fails" do
      let(:refresh_service) { instance_double(TeacherAuth::RefreshToken) }

      before do
        allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
        allow(refresh_service).to receive(:call).and_return(nil)
      end

      it "does not update the TrnRequest" do
        expect {
          described_class.perform_now(trn_request)
        }.not_to(change { trn_request.reload.refresh_token })
      end
    end

    context "when the token is invalid" do
      let(:refresh_service) { instance_double(TeacherAuth::RefreshToken) }

      before do
        allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
        allow(refresh_service).to receive(:call).and_return(:invalid_token)
      end

      it "clears the TrnRequest's auth tokens" do
        described_class.perform_now(trn_request)
        expect(trn_request.reload).to have_attributes(refresh_token: nil, refresh_token_updated_at: nil)
      end
    end

    context "when the queued TrnRequest is destroyed before the job runs" do
      let(:serialized_job) { described_class.new(trn_request).serialize }

      before do
        serialized_job
        trn_request.destroy!
        allow(Sentry).to receive(:capture_exception)
      end

      it "discards the job without reporting to Sentry" do
        expect { ActiveJob::Base.execute(serialized_job) }.not_to raise_error
        expect(Sentry).not_to have_received(:capture_exception)
      end
    end
  end
end
