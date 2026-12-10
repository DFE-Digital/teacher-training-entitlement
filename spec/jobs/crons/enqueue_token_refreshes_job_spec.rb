require "rails_helper"

RSpec.describe Crons::EnqueueTokenRefreshesJob, type: :job do
  describe "#perform" do
    it "enqueues RefreshTeacherTokenJob for TRN requests needing token refresh" do
      trn_request = create(:trn_request, refresh_token: "token", refresh_token_updated_at: 2.days.ago)

      expect { described_class.perform_now }.to have_enqueued_job(RefreshTeacherTokenJob).with(trn_request)
    end

    it "does not enqueue jobs for completed TRN requests" do
      create(:trn_request, :completed, refresh_token: "token", refresh_token_updated_at: 2.days.ago)

      expect { described_class.perform_now }.not_to have_enqueued_job(RefreshTeacherTokenJob)
    end

    it "does not enqueue jobs for TRN requests without a token" do
      create(:trn_request, :without_refresh_token)

      expect { described_class.perform_now }.not_to have_enqueued_job(RefreshTeacherTokenJob)
    end

    it "does not enqueue jobs for TRN requests with recent refresh" do
      create(:trn_request, refresh_token: "token", refresh_token_updated_at: 1.hour.ago)

      expect { described_class.perform_now }.not_to have_enqueued_job(RefreshTeacherTokenJob)
    end

    it "does not enqueue jobs for TRN requests where activation was already requested" do
      create(:trn_request, :activation_requested, refresh_token: "token", refresh_token_updated_at: 2.days.ago)

      expect { described_class.perform_now }.not_to have_enqueued_job(RefreshTeacherTokenJob)
    end
  end
end
