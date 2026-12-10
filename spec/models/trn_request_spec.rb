require "rails_helper"

RSpec.describe TrnRequest, type: :model do
  subject { build(:trn_request) }

  describe "associations" do
    it { is_expected.to belong_to(:teacher) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:one_login_subject) }
    it { is_expected.to validate_uniqueness_of(:one_login_subject) }
    it { is_expected.to validate_uniqueness_of(:teacher_id) }
  end

  describe "paper_trail", :versioning do
    it "skips refresh_token and refresh_token_updated_at from versions and snapshots" do
      trn_request = create(:trn_request, refresh_token: "secret-token", refresh_token_updated_at: Time.current)

      expect {
        trn_request.update!(refresh_token: "new-secret-token", refresh_token_updated_at: 1.hour.from_now)
      }.not_to change(PaperTrail::Version, :count)

      trn_request.complete!

      create_version, update_version = trn_request.versions.to_a
      expect(create_version.object_changes.keys).not_to include("refresh_token", "refresh_token_updated_at")
      expect(update_version.object.keys).not_to include("refresh_token", "refresh_token_updated_at")
      expect(update_version.object_changes.keys).not_to include("refresh_token", "refresh_token_updated_at")
    end
  end

  describe ".requiring_token_refresh" do
    subject { described_class.requiring_token_refresh }

    let!(:needing_refresh) { create(:trn_request, refresh_token: "token", refresh_token_updated_at: 2.days.ago) }

    it "includes pending requests with a refresh token updated more than a day ago and no activation requested" do
      expect(subject).to include(needing_refresh)
    end

    it "excludes completed requests" do
      completed = create(:trn_request, refresh_token: "token", refresh_token_updated_at: 2.days.ago, completed_at: 1.hour.ago)
      expect(subject).not_to include(completed)
    end

    it "excludes requests without a refresh token" do
      no_token = create(:trn_request, :without_refresh_token)
      expect(subject).not_to include(no_token)
    end

    it "excludes requests with a recent refresh" do
      recent = create(:trn_request, refresh_token: "token", refresh_token_updated_at: 1.hour.ago)
      expect(subject).not_to include(recent)
    end

    it "excludes requests where activation was already requested" do
      requested = create(:trn_request, :activation_requested, refresh_token: "token", refresh_token_updated_at: 2.days.ago)
      expect(subject).not_to include(requested)
    end
  end

  describe ".needing_activation_check" do
    subject { described_class.needing_activation_check }

    let!(:needing_check) { create(:trn_request, :activation_requested, refresh_token: "token") }

    it "includes pending requests with a refresh token and activation_requested_at set" do
      expect(subject).to include(needing_check)
    end

    it "excludes completed requests" do
      completed = create(:trn_request, :activation_requested, refresh_token: "token", completed_at: 1.hour.ago)
      expect(subject).not_to include(completed)
    end

    it "excludes requests without a refresh token" do
      no_token = create(:trn_request, :activation_requested, :without_refresh_token)
      expect(subject).not_to include(no_token)
    end

    it "excludes requests without activation_requested_at" do
      not_requested = create(:trn_request, refresh_token: "token", activation_requested_at: nil)
      expect(subject).not_to include(not_requested)
    end
  end

  describe "#requires_token_refresh?" do
    subject { trn_request.requires_token_refresh? }

    context "when pending, teacher has no TRN, has refresh token, and activation not requested" do
      let(:trn_request) { create(:trn_request, refresh_token: "token", activation_requested_at: nil) }

      it { is_expected.to be true }
    end

    context "when completed" do
      let(:trn_request) { create(:trn_request, :completed) }

      it { is_expected.to be false }
    end

    context "when teacher already has a TRN" do
      let(:teacher) { create(:teacher, :with_one_login_id, trn: "1234567") }
      let(:trn_request) { create(:trn_request, teacher:, refresh_token: "token") }

      it { is_expected.to be false }
    end

    context "when refresh token is blank" do
      let(:trn_request) { create(:trn_request, :without_refresh_token) }

      it { is_expected.to be false }
    end

    context "when activation_requested_at is set" do
      let(:trn_request) { create(:trn_request, :activation_requested) }

      it { is_expected.to be false }
    end
  end

  describe "#can_request_trn?" do
    it "returns true when pending, teacher has no TRN, and has refresh token" do
      trn_request = build(:trn_request, refresh_token: "token")
      expect(trn_request.can_request_trn?).to be true
    end

    it "returns false when completed" do
      trn_request = build(:trn_request, :completed, refresh_token: "token")
      expect(trn_request.can_request_trn?).to be false
    end

    it "returns false when teacher already has a TRN" do
      teacher = build(:teacher, :with_one_login_id, trn: "1234567")
      trn_request = build(:trn_request, teacher:, refresh_token: "token")
      expect(trn_request.can_request_trn?).to be false
    end

    it "returns false when refresh token is blank" do
      trn_request = build(:trn_request, :without_refresh_token)
      expect(trn_request.can_request_trn?).to be false
    end
  end

  describe "#clear_auth_tokens!" do
    let(:trn_request) { create(:trn_request, refresh_token: "token", refresh_token_updated_at: 1.day.ago) }

    it "clears refresh_token and refresh_token_updated_at" do
      trn_request.clear_auth_tokens!
      expect(trn_request.reload).to have_attributes(refresh_token: nil, refresh_token_updated_at: nil)
    end

    it "is a no-op if already completed" do
      trn_request.update!(completed_at: 1.hour.ago, refresh_token: "token")

      expect { trn_request.clear_auth_tokens! }.not_to(change { trn_request.reload.attributes })
    end
  end

  describe "#complete!" do
    let(:trn_request) { create(:trn_request, refresh_token: "token", refresh_token_updated_at: 1.day.ago) }

    it "sets completed_at and clears the refresh token" do
      freeze_time do
        trn_request.complete!
        expect(trn_request.reload).to have_attributes(
          completed_at: Time.current,
          refresh_token: nil,
          refresh_token_updated_at: nil,
        )
      end
    end

    it "is a no-op if already completed" do
      original_time = 2.hours.ago.change(usec: 0)
      trn_request.update!(completed_at: original_time, refresh_token: nil, refresh_token_updated_at: nil)

      trn_request.complete!

      expect(trn_request.reload.completed_at).to eq(original_time)
    end
  end
end
