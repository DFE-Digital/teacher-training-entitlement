# frozen_string_literal: true

require "rails_helper"

RSpec.describe Users::FindOrCreateFromTeacherAuth do
  subject(:make_request) { described_class.new(provider_data:, feature_flag_id:).call }

  let(:uid) { "urn:fdc:gov.uk:2022:#{SecureRandom.alphanumeric(43)}" }
  let(:feature_flag_id) { SecureRandom.uuid }
  let(:email) { "user@example.com" }
  let(:trn) { "1234567" }
  let(:verified_name) { %w[Test User] }
  let(:refresh_token) { nil }

  let(:provider_data) do
    OpenStruct.new({
      uid:,
      info: OpenStruct.new({
        email:,
      }),
      extra: OpenStruct.new({
        raw_info: OpenStruct.new({
          trn:,
          verified_name:,
          verified_date_of_birth: "1990-01-01",
        }),
      }),
      credentials: OpenStruct.new({
        refresh_token:,
      }),
    })
  end

  before { create(:user, trn:, archived_at: 1.day.ago) if trn.present? }

  context "when the TRN matches an existing user" do
    let(:user) { create(:user, trn:) }

    before { user }

    it "sets the one_login_id and provider on the user" do
      make_request
      expect(user.reload).to have_attributes(one_login_id: uid, provider: "teacher_auth")
    end

    it "returns the user" do
      expect(make_request).to eq(user)
    end

    context "when user's details have updated" do
      it "updates the user" do
        make_request
        expect(user.reload).to have_attributes(email:, full_name: verified_name.join(" "))
      end
    end
  end

  context "when the TRN matches more than one user" do
    let(:most_recently_updated_user) { create(:user, trn:) }
    let(:older_user) { create(:user, trn:, updated_at: 2.days.ago) }
    let(:application) { create(:application, user: older_user) }

    before do
      travel_to(1.day.ago) { most_recently_updated_user }
      travel_to(2.days.ago) { application }
    end

    it "sets the one_login_id and provider on the most recently updated user" do
      make_request
      expect(most_recently_updated_user.reload).to have_attributes(one_login_id: uid, provider: "teacher_auth")
    end

    it "moves applications to the most recently updated user" do
      make_request
      expect(application.reload.user).to eq(most_recently_updated_user)
    end

    it "archives the other users" do
      make_request
      expect(older_user.reload).to be_archived
    end

    it "creates participant ID records" do
      make_request
      expect(
        most_recently_updated_user.participant_id_changes.find_by(
          from_participant_id: older_user.ecf_id,
          to_participant_id: most_recently_updated_user.ecf_id,
        ),
      ).to be_present
    end

    it "returns the most recently updated user" do
      expect(make_request).to eq(most_recently_updated_user)
    end

    context "when user's details have updated" do
      it "updates the user" do
        make_request
        expect(most_recently_updated_user.reload).to have_attributes(
          email:,
          full_name: verified_name.join(" "),
        )
      end
    end
  end

  shared_examples "logging in using provider and One Login ID" do
    context "when a user exists with the same provider and One Login ID" do
      let(:existing_user) { create(:user, :with_one_login_id, email: "oldemail@example.com", one_login_id: uid) }

      before { existing_user }

      context "when users details have updated" do
        it "updates the user" do
          make_request
          expect(existing_user.reload).to have_attributes(
            email:,
            full_name: verified_name.join(" "),
          )
        end
      end

      context "when the TRN is different" do
        let(:existing_user) { create(:user, :with_one_login_id, email:, one_login_id: uid, trn: "2345678") }

        it "updates the TRN on the user" do
          make_request
          expect(existing_user.reload).to have_attributes(trn:)
        end
      end
    end

    context "when no user exists with the same provider and One Login ID" do
      it "creates a new user" do
        make_request
        expect(User.find_by(provider: "teacher_auth", one_login_id: uid)).to have_attributes(
          email:,
          trn:,
          full_name: verified_name.join(" "),
          date_of_birth: Date.parse("1990-01-01"),
          feature_flag_id:,
        )
      end
    end
  end

  context "when the TRN doesn't match a user" do
    it_behaves_like "logging in using provider and One Login ID"
  end

  context "when no TRN is specified" do
    let(:trn) { nil }
    let(:refresh_token) { "test_refresh_token" }

    context "when a user exists with the same provider and One Login ID" do
      let(:existing_user) { create(:user, :with_one_login_id, one_login_id: uid, trn: nil) }

      before { existing_user }

      it "creates a TrnRequest with refresh_token and refresh_token_updated_at" do
        freeze_time do
          make_request
          expect(existing_user.reload.trn_request).to have_attributes(
            one_login_subject: uid,
            refresh_token: "test_refresh_token",
            refresh_token_updated_at: Time.current,
            completed_at: nil,
          )
          expect(existing_user.refresh_token).to be_nil
        end
      end

      context "when a TrnRequest already exists" do
        let!(:trn_request) do
          create(:trn_request, user: existing_user, one_login_subject: uid, refresh_token: "old_token", refresh_token_updated_at: 2.days.ago)
        end

        it "refreshes the token on the existing TrnRequest" do
          freeze_time do
            expect { make_request }.not_to change(TrnRequest, :count)
            expect(trn_request.reload).to have_attributes(
              refresh_token: "test_refresh_token",
              refresh_token_updated_at: Time.current,
              completed_at: nil,
            )
          end
        end
      end

      context "when the existing user already has a TRN" do
        let(:existing_user) { create(:user, :with_one_login_id, one_login_id: uid, trn: "7654321") }

        it "keeps the existing TRN and does not create a TrnRequest" do
          expect { make_request }.not_to change(TrnRequest, :count)
          expect(existing_user.reload.trn).to eq("7654321")
        end
      end
    end

    context "when an archived user still has an orphaned TrnRequest for the One Login ID" do
      let(:archived_user) { create(:user, :archived, trn: nil) }
      let!(:orphaned_request) { create(:trn_request, user: archived_user, one_login_subject: uid) }

      it "replaces the orphaned TrnRequest and signs in cleanly" do
        created_user = make_request

        expect(TrnRequest.find_by(id: orphaned_request.id)).to be_nil
        expect(created_user.trn_request).to have_attributes(
          one_login_subject: uid,
          refresh_token: "test_refresh_token",
        )
      end
    end

    context "when no user exists with the same provider and One Login ID" do
      it "creates a new user and a TrnRequest with refresh_token and refresh_token_updated_at" do
        freeze_time do
          make_request
          created_user = User.find_by(provider: "teacher_auth", one_login_id: uid)
          expect(created_user).to have_attributes(
            trn: nil,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
          expect(created_user.trn_request).to have_attributes(
            one_login_subject: uid,
            refresh_token: "test_refresh_token",
            refresh_token_updated_at: Time.current,
            completed_at: nil,
          )
        end
      end
    end
  end

  context "when returning with a TRN while an open TrnRequest exists" do
    let(:existing_user) { create(:user, :with_one_login_id, one_login_id: uid, trn: nil) }
    let!(:trn_request) do
      create(:trn_request, user: existing_user, one_login_subject: uid, refresh_token: "old_token", refresh_token_updated_at: 1.day.ago)
    end

    it "records the TRN on the user, completes the TrnRequest, and clears its token" do
      freeze_time do
        make_request
        expect(existing_user.reload.trn).to eq(trn)
        expect(trn_request.reload).to have_attributes(
          completed_at: Time.current,
          refresh_token: nil,
          refresh_token_updated_at: nil,
        )
      end
    end

    context "when the TrnRequest was already completed" do
      let(:completed_at) { 2.hours.ago.change(usec: 0) }

      before do
        existing_user.update!(trn:)
        trn_request.update!(completed_at:, refresh_token: nil, refresh_token_updated_at: nil)
      end

      it "leaves the completed TrnRequest unchanged" do
        make_request
        expect(trn_request.reload.completed_at).to eq(completed_at)
      end
    end
  end

  describe "email clash handling" do
    context "when another user already has the incoming email" do
      context "when clashing user has no TRN" do
        let(:clashing_user) { create(:user, email:, trn: nil) }

        before { clashing_user }

        context "when TRN matches an existing user" do
          let(:user) { create(:user, trn:, email: "old@example.com") }

          before { user }

          it "archives the clashing user" do
            make_request
            expect(clashing_user.reload).to be_archived
          end

          it "updates the matched user with the new email" do
            make_request
            expect(user.reload.email).to eq(email)
          end

          context "when clashing user has applications" do
            let!(:clashing_application) { create(:application, user: clashing_user) }

            it "moves applications to the matched user" do
              make_request
              expect(clashing_application.reload.user).to eq(user)
            end
          end
        end

        context "when one_login_id matches an existing user" do
          let(:trn) { nil }
          let(:existing_user) { create(:user, :with_one_login_id, one_login_id: uid, email: "old@example.com") }

          before { existing_user }

          it "archives the clashing user" do
            make_request
            expect(clashing_user.reload).to be_archived
          end

          it "updates the matched user with the new email" do
            make_request
            expect(existing_user.reload.email).to eq(email)
          end

          context "when clashing user has applications" do
            let!(:clashing_application) { create(:application, user: clashing_user) }

            it "moves applications to the matched user" do
              make_request
              expect(clashing_application.reload.user).to eq(existing_user)
            end
          end
        end

        context "when creating a new user" do
          let(:trn) { nil }

          it "archives the clashing user" do
            make_request
            expect(clashing_user.reload).to be_archived
          end

          it "creates the new user with the email" do
            make_request
            expect(User.find_by(one_login_id: uid).email).to eq(email)
          end
        end
      end

      context "when clashing user has a TRN (different verified person)" do
        let(:clashing_user) { create(:user, email:, trn: "9999999") }

        before { clashing_user }

        context "when TRN matches an existing user" do
          let(:user) { create(:user, trn:, email: "old@example.com") }

          before { user }

          it "archives the clashing user" do
            make_request
            expect(clashing_user.reload).to be_archived
          end

          it "updates the matched user with the new email" do
            make_request
            expect(user.reload.email).to eq(email)
          end

          context "when clashing user has applications" do
            let!(:clashing_application) { create(:application, user: clashing_user) }

            it "does not move applications (different verified person)" do
              make_request
              expect(clashing_application.reload.user).to eq(clashing_user)
            end
          end
        end

        context "when one_login_id matches an existing user" do
          let(:trn) { nil }
          let(:existing_user) { create(:user, :with_one_login_id, one_login_id: uid, email: "old@example.com") }

          before { existing_user }

          it "archives the clashing user" do
            make_request
            expect(clashing_user.reload).to be_archived
          end

          it "updates the matched user with the new email" do
            make_request
            expect(existing_user.reload.email).to eq(email)
          end

          context "when clashing user has applications" do
            let!(:clashing_application) { create(:application, user: clashing_user) }

            it "does not move applications (different verified person)" do
              make_request
              expect(clashing_application.reload.user).to eq(clashing_user)
            end
          end
        end
      end
    end
  end
end
