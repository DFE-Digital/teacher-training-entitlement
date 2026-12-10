# frozen_string_literal: true

require "rails_helper"

RSpec.describe Participants::ChangeTrn, type: :model do
  subject { described_class.new(trn: trn, teacher: teacher) }

  let(:teacher) { create(:teacher, trn: original_trn) }
  let(:original_trn) { "1234567" }
  let(:trn) { "2345678" }

  describe "validations" do
    it "does not allow a blank TRN" do
      expect(subject).to validate_presence_of(:trn).with_message(:blank).with_message("TRN can't be blank")
    end

    it "does not allow forbidden TRNs" do
      expect(subject).not_to allow_value("0000000").for(:trn).with_message("You must enter a valid TRN")
    end

    it "does not allow non-numeric characters" do
      expect(subject).not_to allow_value("AA99/12345").for(:trn).with_message("TRN must only contain numbers")
    end

    it "does not allow less than 7 characters" do
      expect(subject).not_to allow_value("1234").for(:trn).with_message("TRN is the wrong length (should be 7 characters)")
    end

    it "does not allow more than 7 characters" do
      expect(subject).not_to allow_value("99123456").for(:trn).with_message("TRN is the wrong length (should be 7 characters)")
    end

    it "does not allow a nil teacher" do
      expect(subject).not_to allow_value(nil).for(:teacher).with_message("Teacher not found")
    end
  end

  describe "#change_trn" do
    subject { described_class.new(trn: trn, teacher: teacher).change_trn }

    it "updates the teacher's TRN" do
      expect { subject }.to change(teacher, :trn).from(original_trn).to(trn)
    end

    context "when the TRN has whitespace" do
      let(:trn) { "  2345  678  " }

      it "strips whitespace" do
        expect { subject }.to change(teacher, :trn).from(original_trn).to("2345678")
      end
    end

    context "when the the TRN is blank" do
      let(:trn) { "" }

      it "does not update the TRN" do
        expect { subject }.not_to change(teacher, :trn)
      end

      it "returns false" do
        expect(subject).to be false
      end
    end

    context "when the teacher is nil" do
      let(:teacher) { nil }

      it "returns false" do
        expect(subject).to be false
      end
    end

    context "when trn_lookup_status has a value" do
      let(:teacher) { create(:teacher, trn: original_trn, trn_lookup_status: "Failed") }

      it "updates trn_lookup_status to nil" do
        expect { subject }.to change(teacher, :trn_lookup_status).to(nil)
      end
    end

    context "when the teacher has a pending TrnRequest" do
      let(:teacher) { create(:teacher, :with_one_login_id, trn: nil) }
      let!(:trn_request) { create(:trn_request, teacher:, refresh_token: "token", refresh_token_updated_at: 1.day.ago) }

      it "completes the TrnRequest and clears its refresh token" do
        freeze_time do
          expect(subject).to be true
          expect(teacher.reload.trn).to eq(trn)
          expect(trn_request.reload).to have_attributes(
            completed_at: Time.current,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
        end
      end
    end
  end
end
