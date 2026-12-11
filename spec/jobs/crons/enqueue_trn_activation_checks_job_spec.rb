require "rails_helper"

RSpec.describe Crons::EnqueueTrnActivationChecksJob, type: :job do
  describe "#perform" do
    it "enqueues RequestTrnJob only for pending TRN requests needing activation check" do
      needing_check = create(:trn_request, :activation_requested, refresh_token: "token")
      create(:trn_request, :activation_requested, :completed, refresh_token: "token")
      create(:trn_request, :activation_requested, :without_refresh_token)
      create(:trn_request, refresh_token: "token", activation_requested_at: nil)

      expect { described_class.perform_now }.to have_enqueued_job(RequestTrnJob).with(needing_check).once
    end
  end
end
