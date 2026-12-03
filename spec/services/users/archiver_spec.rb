require "rails_helper"

RSpec.describe Users::Archiver do
  let(:user) { create(:user, :with_one_login_id, email: "test1@example.com") }
  let(:archive_time) { 2.days.ago }

  subject { described_class.new(user:) }

  describe ".archive!" do
    it "archives user" do
      expect(user).not_to be_archived

      travel_to archive_time do
        subject.archive!
      end

      expect(user.archived_email).to eq("test1@example.com")
      expect(user.email).to eq("archived-test1@example.com")
      expect(user.one_login_id).to be_nil
      expect(user.provider).to be_nil
      expect(user.archived_at.to_s).to eq(archive_time.to_s)
      expect(user).to be_archived
    end

    context "when the user has a TrnRequest" do
      let!(:trn_request) { create(:trn_request, user:, one_login_subject: user.one_login_id) }

      it "destroys the TrnRequest so the One Login subject is freed" do
        expect { subject.archive! }.to change(TrnRequest, :count).by(-1)
        expect(TrnRequest.find_by(id: trn_request.id)).to be_nil
      end
    end

    context "when already archived" do
      let(:user) { create(:user, :archived) }

      it "raises error" do
        expect(user).to be_archived

        expect {
          subject.archive!
        }.to raise_error ArgumentError, "User already archived"
      end
    end
  end

  describe ".set_one_login_id_to_nil!" do
    let(:user) { create(:user, :archived, :with_one_login_id) }

    it "sets one_login_id to nil" do
      subject.set_one_login_id_to_nil!

      expect(user.one_login_id).to be_nil
    end
  end
end
