require "rails_helper"

RSpec.describe Trs::TrnRequestCompletedProcessor do
  subject(:process) { described_class.new(webhook_message).call }

  let(:teacher) { create(:teacher, :with_one_login_id, trn: nil) }
  let!(:trn_request) do
    create(
      :trn_request,
      teacher:,
      one_login_subject: teacher.one_login_id,
      refresh_token: "refresh-token",
      refresh_token_updated_at: 1.hour.ago,
      activation_requested_at: 1.day.ago,
    )
  end

  let(:webhook_message) do
    create(
      :trs_webhook_message,
      :trn_request_completed,
      one_login_id: trn_request.one_login_subject,
      trn: "7654321",
    )
  end

  it "sets the TRN on the teacher, completes the request, and clears the refresh token" do
    freeze_time do
      process

      expect(teacher.reload.trn).to eq("7654321")
      expect(trn_request.reload).to have_attributes(
        completed_at: Time.current,
        refresh_token: nil,
        refresh_token_updated_at: nil,
      )
    end
  end

  it "marks the message as processed" do
    process

    expect(webhook_message.reload).to have_attributes(status: "processed", processed_at: be_present)
  end

  it "takes the TRN request out of activation polling" do
    expect { process }.to change { TrnRequest.needing_activation_check.include?(trn_request) }.from(true).to(false)
  end

  context "when the TRN request has no refresh token" do
    let!(:trn_request) do
      create(
        :trn_request,
        :without_refresh_token,
        teacher:,
        one_login_subject: teacher.one_login_id,
      )
    end

    it "still records the TRN and completes the request" do
      process

      expect(teacher.reload.trn).to eq("7654321")
      expect(trn_request.reload).to be_completed
      expect(webhook_message.reload).to have_attributes(status: "processed")
    end
  end

  context "when the TRN request was already completed by sign-in" do
    let(:completed_at) { 30.minutes.ago.change(usec: 0) }

    before do
      teacher.update!(trn: "7654321")
      trn_request.update!(completed_at:, refresh_token: nil, refresh_token_updated_at: nil)
    end

    it "marks the message as processed without changing the teacher or request" do
      allow(Sentry).to receive(:capture_message)

      expect { process }.not_to(change { [teacher.reload.attributes, trn_request.reload.attributes] })

      expect(webhook_message.reload).to have_attributes(
        status: "processed",
        status_comment: "TRN request already completed",
        processed_at: be_present,
      )
      expect(Sentry).not_to have_received(:capture_message)
    end
  end

  shared_examples "a failed message" do |comment|
    it "marks the message as failed without changing the teacher or TRN request" do
      expect { process }.not_to(change { [teacher.reload.attributes, trn_request.reload.attributes] })

      expect(webhook_message.reload).to have_attributes(status: "failed", status_comment: comment)
    end

    it "reports to Sentry" do
      allow(Sentry).to receive(:capture_message)

      process

      expect(Sentry).to have_received(:capture_message).with("[TRS webhook] #{comment}", anything)
    end
  end

  context "when the TRN request teacher is archived" do
    let(:teacher) { create(:teacher, :archived, trn: nil) }
    let!(:trn_request) { create(:trn_request, teacher:, one_login_subject: "archived-subject") }

    it_behaves_like "a failed message", "TRN request teacher is archived"
  end

  context "when the TRN request teacher already has a different TRN" do
    let(:teacher) { create(:teacher, :with_one_login_id, trn: "1111111") }

    it_behaves_like "a failed message", "Teacher already has a different TRN"
  end

  context "when another active teacher already holds the TRN" do
    let!(:other_teacher) { create(:teacher, trn: "7654321") }
    let!(:other_application) { create(:application, teacher: other_teacher) }

    it_behaves_like "a failed message", "TRN already belongs to another teacher"

    it "leaves the other teacher and their applications unchanged" do
      process

      expect(other_teacher.reload).not_to be_archived
      expect(other_application.reload.teacher).to eq(other_teacher)
    end
  end

  context "when only an archived teacher has the TRN" do
    before { create(:teacher, :archived, trn: "7654321") }

    it "records the TRN and completes the request" do
      process

      expect(teacher.reload.trn).to eq("7654321")
      expect(trn_request.reload).to be_completed
      expect(webhook_message.reload).to have_attributes(status: "processed")
    end
  end

  context "when no TRN request has the One Login subject" do
    let(:webhook_message) do
      create(
        :trs_webhook_message,
        :trn_request_completed,
        one_login_id: "unknown",
        trn: "7654321",
      )
    end

    it_behaves_like "a failed message", "No TRN request found with this One Login subject"
  end

  context "when the message has no TRN" do
    let(:webhook_message) do
      create(
        :trs_webhook_message,
        :trn_request_completed,
        one_login_id: trn_request.one_login_subject,
        trn: nil,
      )
    end

    it_behaves_like "a failed message", "Message has no trnRequest.trn"
  end

  context "when the message has no One Login subject" do
    let(:webhook_message) do
      create(
        :trs_webhook_message,
        :trn_request_completed,
        one_login_id: nil,
      )
    end

    it_behaves_like "a failed message", "Message has no trnRequest.oneLoginUserSubject"
  end
end
