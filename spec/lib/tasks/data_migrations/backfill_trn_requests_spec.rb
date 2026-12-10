require "rails_helper"

RSpec.describe "data_migrations:backfill_trn_requests" do
  subject(:run_task) { Rake::Task["data_migrations:backfill_trn_requests"].invoke }

  after { Rake::Task["data_migrations:backfill_trn_requests"].reenable }

  it "creates a TrnRequest for each active TRN-less teacher with a One Login ID, preserving encrypted tokens" do
    token_updated_at = 2.days.ago.change(usec: 0)
    requested_at = 1.day.ago.change(usec: 0)

    teacher_with_token = create(
      :teacher,
      :with_one_login_id,
      trn: nil,
      refresh_token: "live-secret-refresh-token",
      refresh_token_updated_at: token_updated_at,
      trn_requested_at: requested_at,
    )
    teacher_without_token = create(
      :teacher,
      :with_one_login_id,
      trn: nil,
      refresh_token: nil,
      refresh_token_updated_at: nil,
      trn_requested_at: nil,
    )
    teacher_with_trn = create(:teacher, :with_one_login_id, trn: "1234567")
    archived_teacher = create(:teacher, :archived, trn: nil)
    teacher_without_one_login = create(:teacher, trn: nil, one_login_id: nil)

    run_task

    expect(TrnRequest.count).to eq(2)

    expect(teacher_with_token.reload.trn_request).to have_attributes(
      one_login_subject: teacher_with_token.one_login_id,
      refresh_token: "live-secret-refresh-token",
      refresh_token_updated_at: token_updated_at,
      activation_requested_at: requested_at,
      completed_at: nil,
    )
    expect(teacher_with_token.refresh_token).to eq("live-secret-refresh-token")

    expect(teacher_without_token.reload.trn_request).to have_attributes(
      one_login_subject: teacher_without_token.one_login_id,
      refresh_token: nil,
      refresh_token_updated_at: nil,
      activation_requested_at: nil,
      completed_at: nil,
    )

    expect(teacher_with_trn.reload.trn_request).to be_nil
    expect(archived_teacher.reload.trn_request).to be_nil
    expect(teacher_without_one_login.reload.trn_request).to be_nil
  end

  it "is idempotent and leaves existing TrnRequest records untouched" do
    teacher = create(:teacher, :with_one_login_id, trn: nil, refresh_token: "old-token", refresh_token_updated_at: 3.days.ago)
    existing = create(:trn_request, teacher:, one_login_subject: teacher.one_login_id, refresh_token: "newer-rotated-token")

    expect { run_task }.not_to change(TrnRequest, :count)
    expect(existing.reload.refresh_token).to eq("newer-rotated-token")
  end
end
