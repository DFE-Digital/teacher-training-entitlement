# frozen_string_literal: true

require "rails_helper"

RSpec.describe Teachers::FindOrCreateFromTeacherAuth do
  subject(:make_request) { described_class.new(provider_data:, feature_flag_id:).call }

  let(:uid) { "urn:fdc:gov.uk:2022:#{SecureRandom.alphanumeric(43)}" }
  let(:feature_flag_id) { SecureRandom.uuid }
  let(:email) { "user@example.com" }
  let(:trn) { "1234567" }
  let(:verified_name) { %w[Test Teacher] }
  let(:refresh_token) { nil }

  let(:provider_data) do
    OpenStruct.new({
      uid:,
      info: OpenStruct.new({
        email:,
      }),
      extra: OpenStruct.new({
        raw_info: {
          trn:,
          verified_name:,
          verified_date_of_birth: "1990-01-01",
        }.with_indifferent_access,
      }),
      credentials: OpenStruct.new({
        refresh_token:,
      }),
    })
  end

  before { create(:teacher, trn:, archived_at: 1.day.ago) if trn.present? }

  context "when the TRN matches an existing teacher" do
    let(:teacher) { create(:teacher, trn:) }

    before { teacher }

    it "sets the one_login_id and provider on the teacher" do
      make_request
      expect(teacher.reload).to have_attributes(one_login_id: uid, provider: "teacher_auth")
    end

    it "returns the teacher" do
      expect(make_request).to eq(teacher)
    end

    context "when teacher's details have updated" do
      it "updates the teacher" do
        make_request
        expect(teacher.reload).to have_attributes(email:, full_name: verified_name.join(" "))
      end

      it "updates the email on the teacher's applications" do
        application = create(:application, teacher:)

        expect { make_request }.to change { application.reload.email }.to(email)
      end

      it "attributes the application email change to the teacher", :versioning do
        application = create(:application, teacher:)
        make_request

        expect(application.versions.last.whodunnit).to eq("Public User #{teacher.id}")
      end
    end
  end

  context "when the TRN matches more than one teacher" do
    let(:most_recently_updated_teacher) { create(:teacher, trn:) }
    let(:older_teacher) { create(:teacher, trn:, updated_at: 2.days.ago) }
    let(:application) { create(:application, teacher: older_teacher) }

    before do
      travel_to(1.day.ago) { most_recently_updated_teacher }
      travel_to(2.days.ago) { application }
    end

    it "sets the one_login_id and provider on the most recently updated teacher" do
      make_request
      expect(most_recently_updated_teacher.reload).to have_attributes(one_login_id: uid, provider: "teacher_auth")
    end

    it "moves applications to the most recently updated teacher" do
      make_request
      expect(application.reload.teacher).to eq(most_recently_updated_teacher)
    end

    it "archives the other teachers" do
      make_request
      expect(older_teacher.reload).to be_archived
    end

    it "creates participant ID records" do
      make_request
      expect(
        most_recently_updated_teacher.participant_id_changes.find_by(
          from_participant_id: older_teacher.ecf_id,
          to_participant_id: most_recently_updated_teacher.ecf_id,
        ),
      ).to be_present
    end

    it "returns the most recently updated teacher" do
      expect(make_request).to eq(most_recently_updated_teacher)
    end

    context "when teacher's details have updated" do
      it "updates the teacher" do
        make_request
        expect(most_recently_updated_teacher.reload).to have_attributes(
          email:,
          full_name: verified_name.join(" "),
        )
      end
    end
  end

  shared_examples "logging in using provider and One Login ID" do
    context "when a teacher exists with the same provider and One Login ID" do
      let(:existing_teacher) { create(:teacher, :with_one_login_id, email: "oldemail@example.com", one_login_id: uid) }

      before { existing_teacher }

      context "when teachers details have updated" do
        it "updates the teacher" do
          make_request
          expect(existing_teacher.reload).to have_attributes(
            email:,
            full_name: verified_name.join(" "),
          )
        end
      end

      context "when the TRN is different" do
        let(:existing_teacher) { create(:teacher, :with_one_login_id, email:, one_login_id: uid, trn: "2345678") }

        it "updates the TRN on the teacher" do
          make_request
          expect(existing_teacher.reload).to have_attributes(trn:)
        end
      end
    end

    context "when no teacher exists with the same provider and One Login ID" do
      it "creates a new teacher" do
        make_request
        expect(Teacher.find_by(provider: "teacher_auth", one_login_id: uid)).to have_attributes(
          email:,
          trn:,
          full_name: verified_name.join(" "),
          date_of_birth: Date.parse("1990-01-01"),
          feature_flag_id:,
        )
      end
    end
  end

  context "when the TRN doesn't match a teacher" do
    it_behaves_like "logging in using provider and One Login ID"
  end

  context "when no TRN is specified" do
    let(:trn) { nil }
    let(:refresh_token) { "test_refresh_token" }

    context "when a teacher exists with the same provider and One Login ID" do
      let(:existing_teacher) { create(:teacher, :with_one_login_id, one_login_id: uid, trn: nil) }

      before { existing_teacher }

      it "creates a TrnRequest with refresh_token and refresh_token_updated_at" do
        freeze_time do
          make_request
          expect(existing_teacher.reload.trn_request).to have_attributes(
            one_login_subject: uid,
            refresh_token: "test_refresh_token",
            refresh_token_updated_at: Time.current,
            completed_at: nil,
          )
          expect(existing_teacher.refresh_token).to be_nil
        end
      end

      context "when a TrnRequest already exists" do
        let!(:trn_request) do
          create(:trn_request, teacher: existing_teacher, one_login_subject: uid, refresh_token: "old_token", refresh_token_updated_at: 2.days.ago)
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

      context "when the existing teacher already has a TRN" do
        let(:existing_teacher) { create(:teacher, :with_one_login_id, one_login_id: uid, trn: "7654321") }

        it "keeps the existing TRN and does not create a TrnRequest" do
          expect { make_request }.not_to change(TrnRequest, :count)
          expect(existing_teacher.reload.trn).to eq("7654321")
        end
      end
    end

    context "when an archived teacher still has an orphaned TrnRequest for the One Login ID" do
      let(:archived_teacher) { create(:teacher, :archived, trn: nil) }
      let!(:orphaned_request) { create(:trn_request, teacher: archived_teacher, one_login_subject: uid) }

      it "replaces the orphaned TrnRequest and signs in cleanly" do
        created_teacher = make_request

        expect(TrnRequest.find_by(id: orphaned_request.id)).to be_nil
        expect(created_teacher.trn_request).to have_attributes(
          one_login_subject: uid,
          refresh_token: "test_refresh_token",
        )
      end
    end

    context "when no teacher exists with the same provider and One Login ID" do
      it "creates a new teacher and a TrnRequest with refresh_token and refresh_token_updated_at" do
        freeze_time do
          make_request
          created_teacher = Teacher.find_by(provider: "teacher_auth", one_login_id: uid)
          expect(created_teacher).to have_attributes(
            trn: nil,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
          expect(created_teacher.trn_request).to have_attributes(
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
    let(:existing_teacher) { create(:teacher, :with_one_login_id, one_login_id: uid, trn: nil) }
    let!(:trn_request) do
      create(:trn_request, teacher: existing_teacher, one_login_subject: uid, refresh_token: "old_token", refresh_token_updated_at: 1.day.ago)
    end

    it "records the TRN on the teacher, completes the TrnRequest, and clears its token" do
      freeze_time do
        make_request
        expect(existing_teacher.reload.trn).to eq(trn)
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
        existing_teacher.update!(trn:)
        trn_request.update!(completed_at:, refresh_token: nil, refresh_token_updated_at: nil)
      end

      it "leaves the completed TrnRequest unchanged" do
        make_request
        expect(trn_request.reload.completed_at).to eq(completed_at)
      end
    end
  end

  describe "email clash handling" do
    context "when another teacher already has the incoming email" do
      context "when clashing teacher has no TRN" do
        let(:clashing_teacher) { create(:teacher, email:, trn: nil) }

        before { clashing_teacher }

        context "when TRN matches an existing teacher" do
          let(:teacher) { create(:teacher, trn:, email: "old@example.com") }

          before { teacher }

          it "archives the clashing teacher" do
            make_request
            expect(clashing_teacher.reload).to be_archived
          end

          it "updates the matched teacher with the new email" do
            make_request
            expect(teacher.reload.email).to eq(email)
          end

          context "when clashing teacher has applications" do
            let!(:clashing_application) { create(:application, teacher: clashing_teacher) }

            it "moves applications to the matched teacher" do
              make_request
              expect(clashing_application.reload.teacher).to eq(teacher)
            end
          end
        end

        context "when one_login_id matches an existing teacher" do
          let(:trn) { nil }
          let(:existing_teacher) { create(:teacher, :with_one_login_id, one_login_id: uid, email: "old@example.com") }

          before { existing_teacher }

          it "archives the clashing teacher" do
            make_request
            expect(clashing_teacher.reload).to be_archived
          end

          it "updates the matched teacher with the new email" do
            make_request
            expect(existing_teacher.reload.email).to eq(email)
          end

          context "when clashing teacher has applications" do
            let!(:clashing_application) { create(:application, teacher: clashing_teacher) }

            it "moves applications to the matched teacher" do
              make_request
              expect(clashing_application.reload.teacher).to eq(existing_teacher)
            end
          end
        end

        context "when creating a new teacher" do
          let(:trn) { nil }

          it "archives the clashing teacher" do
            make_request
            expect(clashing_teacher.reload).to be_archived
          end

          it "creates the new teacher with the email" do
            make_request
            expect(Teacher.find_by(one_login_id: uid).email).to eq(email)
          end
        end
      end

      context "when clashing teacher has a TRN (different verified person)" do
        let(:clashing_teacher) { create(:teacher, email:, trn: "9999999") }

        before { clashing_teacher }

        context "when TRN matches an existing teacher" do
          let(:teacher) { create(:teacher, trn:, email: "old@example.com") }

          before { teacher }

          it "archives the clashing teacher" do
            make_request
            expect(clashing_teacher.reload).to be_archived
          end

          it "updates the matched teacher with the new email" do
            make_request
            expect(teacher.reload.email).to eq(email)
          end

          context "when clashing teacher has applications" do
            let!(:clashing_application) { create(:application, teacher: clashing_teacher) }

            it "does not move applications (different verified person)" do
              make_request
              expect(clashing_application.reload.teacher).to eq(clashing_teacher)
            end
          end
        end

        context "when one_login_id matches an existing teacher" do
          let(:trn) { nil }
          let(:existing_teacher) { create(:teacher, :with_one_login_id, one_login_id: uid, email: "old@example.com") }

          before { existing_teacher }

          it "archives the clashing teacher" do
            make_request
            expect(clashing_teacher.reload).to be_archived
          end

          it "updates the matched teacher with the new email" do
            make_request
            expect(existing_teacher.reload.email).to eq(email)
          end

          context "when clashing teacher has applications" do
            let!(:clashing_application) { create(:application, teacher: clashing_teacher) }

            it "does not move applications (different verified person)" do
              make_request
              expect(clashing_application.reload.teacher).to eq(clashing_teacher)
            end
          end
        end
      end
    end
  end
end
