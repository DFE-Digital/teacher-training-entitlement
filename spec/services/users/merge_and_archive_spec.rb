require "rails_helper"

RSpec.describe Users::MergeAndArchive do
  let(:user_to_merge) { create(:user, :with_one_login_id) }
  let(:user_to_keep) { create(:user) }
  let(:course) { create(Course::IDENTIFIERS.first.to_sym) }

  let!(:user_to_keep_rejected_application) { create(:application, :rejected, :for_cohort_starting_on, user: user_to_keep, course:, registration_starts_at: Date.new(2021, 4, 1)) }
  let!(:user_to_keep_pending_application) { create(:application, :pending, :for_cohort_starting_on, user: user_to_keep, course:, registration_starts_at: Date.new(2021, 5, 1)) }
  let!(:user_to_keep_accepted_application) { create(:application, :accepted, :for_cohort_starting_on, user: user_to_keep, course:, registration_starts_at: Date.new(2021, 6, 1)) }

  let!(:user_to_merge_rejected_application) { create(:application, :rejected, :for_cohort_starting_on, user: user_to_merge, course:, registration_starts_at: Date.new(2021, 7, 1)) }
  let!(:user_to_merge_pending_application) { create(:application, :pending, :for_cohort_starting_on, user: user_to_merge, course:, registration_starts_at: Date.new(2021, 8, 1)) }
  let!(:user_to_merge_accepted_application) { create(:application, :accepted, :for_cohort_starting_on, user: user_to_merge, course:, registration_starts_at: Date.new(2021, 9, 1)) }

  let!(:existing_participant_id_change) { create(:participant_id_change, user: user_to_merge) }

  it "does not expose internal attributes" do
    expect { described_class.new(user_to_merge:, user_to_keep:).user_to_merge }.to raise_error(NameError)
    expect { described_class.new(user_to_merge:, user_to_keep:).user_to_keep }.to raise_error(NameError)
  end

  describe ".call" do
    subject { described_class.new(user_to_merge:, user_to_keep:).call(dry_run:) }

    context "when dry run false" do
      let(:dry_run) { false }

      it "moves all applications from the user to merge to the user to keep" do
        subject
        expect(user_to_keep.applications.to_a).to contain_exactly(user_to_keep_rejected_application,
                                                                  user_to_keep_pending_application,
                                                                  user_to_keep_accepted_application,
                                                                  user_to_merge_rejected_application,
                                                                  user_to_merge_pending_application,
                                                                  user_to_merge_accepted_application)
      end

      it "archives the user to merge" do
        subject
        expect(user_to_merge.reload).to be_archived
      end

      it "keeps the user to keep" do
        subject
        expect(user_to_keep).not_to be_archived
      end

      it "creates a participant id change" do
        subject
        expect(user_to_keep.participant_id_changes.first).to have_attributes(from_participant_id: user_to_merge.ecf_id, to_participant_id: user_to_keep.ecf_id)
      end

      it "moves existing participant id changes" do
        subject
        expect(existing_participant_id_change.reload.user).to eq user_to_keep
      end

      context "when there is already a participant id change" do
        before { create(:participant_id_change, user: user_to_keep, from_participant_id: user_to_merge.ecf_id, to_participant_id: user_to_keep.ecf_id) }

        it "does not create a duplicate participant id change" do
          subject
          expect(user_to_keep.participant_id_changes).to contain_exactly(
            an_object_having_attributes(from_participant_id: user_to_merge.ecf_id, to_participant_id: user_to_keep.ecf_id),
            existing_participant_id_change.reload,
          )
        end
      end

      context "when only the user to merge has a one_login_id" do
        context "when set_one_login_id is false" do
          it "does not update the user to keep one_login_id" do
            expect { subject }.not_to(change { user_to_keep.reload.one_login_id })
          end
        end

        context "when set_one_login_id is true" do
          subject { described_class.new(user_to_merge:, user_to_keep:, set_one_login_id: true).call(dry_run:) }

          it "sets the user to keep one_login_id to the one from the user to merge" do
            expect { subject }.to change { user_to_keep.reload.one_login_id }.to(user_to_merge.one_login_id)
          end
        end
      end

      context "when the user to merge has a TrnRequest" do
        let(:user_to_merge) { create(:user, :with_one_login_id, trn: nil) }
        let!(:trn_request) { create(:trn_request, user: user_to_merge, one_login_subject: user_to_merge.one_login_id) }

        context "when the user to keep has no TRN, no TrnRequest, and receives the One Login ID" do
          subject { described_class.new(user_to_merge:, user_to_keep:, set_one_login_id: true).call(dry_run:) }

          let(:user_to_keep) { create(:user, trn: nil, one_login_id: nil) }

          it "moves the TrnRequest to the user to keep" do
            subject
            expect(trn_request.reload.user).to eq(user_to_keep)
          end
        end

        context "when the user to keep has a different One Login ID" do
          let(:user_to_keep) { create(:user, :with_one_login_id, trn: nil) }

          it "destroys the merged user's TrnRequest" do
            expect { subject }.to change(TrnRequest, :count).by(-1)
            expect(TrnRequest.find_by(id: trn_request.id)).to be_nil
          end
        end

        context "when the user to keep already has a TRN" do
          it "destroys the merged user's TrnRequest" do
            expect { subject }.to change(TrnRequest, :count).by(-1)
            expect(TrnRequest.find_by(id: trn_request.id)).to be_nil
          end
        end
      end
    end

    context "when dry run true" do
      let(:dry_run) { true }

      it "does not change any users" do
        expect { subject }.not_to(change { User.all.pluck(:archived_at) })
      end

      it "does not change any applications" do
        expect { subject }.not_to(change { Application.all.pluck(:user_id) })
      end
    end
  end
end
