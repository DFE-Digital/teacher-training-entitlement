require "rails_helper"

RSpec.describe Teachers::Archiver do
  let(:teacher) { create(:teacher, :with_one_login_id, email: "test1@example.com") }
  let(:archive_time) { 2.days.ago }

  subject { described_class.new(teacher:) }

  describe ".archive!" do
    it "archives teacher" do
      expect(teacher).not_to be_archived

      travel_to archive_time do
        subject.archive!
      end

      expect(teacher.archived_email).to eq("test1@example.com")
      expect(teacher.email).to eq("archived-test1@example.com")
      expect(teacher.one_login_id).to be_nil
      expect(teacher.provider).to be_nil
      expect(teacher.archived_at.to_s).to eq(archive_time.to_s)
      expect(teacher).to be_archived
    end

    it "gives the teacher's applications the archived email" do
      application = create(:application, teacher:)

      subject.archive!

      expect(application.reload.email).to eq("archived-test1@example.com")
    end

    context "when the teacher has a TrnRequest" do
      let!(:trn_request) { create(:trn_request, teacher:, one_login_subject: teacher.one_login_id) }

      it "destroys the TrnRequest so the One Login subject is freed" do
        expect { subject.archive! }.to change(TrnRequest, :count).by(-1)
        expect(TrnRequest.find_by(id: trn_request.id)).to be_nil
      end
    end

    context "when already archived" do
      let(:teacher) { create(:teacher, :archived) }

      it "raises error" do
        expect(teacher).to be_archived

        expect {
          subject.archive!
        }.to raise_error ArgumentError, "Teacher already archived"
      end
    end
  end

  describe ".set_one_login_id_to_nil!" do
    let(:teacher) { create(:teacher, :archived, :with_one_login_id) }

    it "sets one_login_id to nil" do
      subject.set_one_login_id_to_nil!

      expect(teacher.one_login_id).to be_nil
    end
  end
end
