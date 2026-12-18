require "rails_helper"

RSpec.describe Teachers::ResolveTrn do
  subject(:resolve) { described_class.new(teacher:, trn:).call }

  let(:trn) { "7654321" }
  let(:teacher) { create(:teacher, :with_one_login_id, trn: nil) }
  let!(:trn_request) { create(:trn_request, :activation_requested, teacher:) }

  context "when no other active teacher holds the TRN" do
    it "returns an assigned result" do
      expect(resolve).to have_attributes(status: :assigned, teacher:, message: nil, resolved?: true, assigned?: true)
    end

    it "assigns the TRN and completes the TRN request" do
      freeze_time do
        resolve

        expect(teacher.reload.trn).to eq(trn)
        expect(trn_request.reload).to have_attributes(
          completed_at: Time.current,
          refresh_token: nil,
          refresh_token_updated_at: nil,
        )
      end
    end

    it "updates significantly_updated_at" do
      teacher.update_columns(significantly_updated_at: 2.days.ago)

      freeze_time do
        expect { resolve }.to change { teacher.reload.significantly_updated_at }.to(be_within(1.second).of(Time.current))
      end
    end

    context "when the teacher has no TrnRequest" do
      let(:teacher) { create(:teacher, trn: "1111111") }
      let(:trn_request) { nil }

      it "replaces the TRN in place" do
        expect(resolve).to have_attributes(status: :assigned, teacher:)
        expect(teacher.reload.trn).to eq(trn)
      end
    end

    context "when only an archived teacher holds the TRN" do
      before { create(:teacher, :archived, trn:) }

      it "ignores the archived teacher and assigns the TRN" do
        expect(resolve).to be_assigned
        expect(teacher.reload.trn).to eq(trn)
        expect(trn_request.reload).to be_completed
      end
    end
  end

  context "when another active teacher already holds the TRN" do
    let!(:existing_teacher) { create(:teacher, trn:, email: "existing@example.com") }

    context "and there is no course and cohort overlap" do
      let!(:existing_application) { create(:application, :accepted, teacher: existing_teacher, course_cohort: create(:course_cohort, course: create(:course))) }
      let!(:waiting_application) { create(:application, :accepted, teacher:, course_cohort: create(:course_cohort, course: create(:course)), email: "waiting-app@example.com") }
      let!(:prior_id_change) { create(:participant_id_change, teacher:) }

      it "returns a merged result pointing to the surviving teacher" do
        expect(resolve).to have_attributes(
          status: :merged,
          teacher: existing_teacher,
          message: "Merged teacher #{teacher.id} into teacher #{existing_teacher.id}",
          resolved?: true,
          merged?: true,
        )
      end

      it "moves applications and preserves their contact email" do
        resolve

        expect(existing_teacher.applications.reload).to contain_exactly(existing_application, waiting_application)
        expect(waiting_application.reload.email).to eq("waiting-app@example.com")
      end

      it "bumps updated_at and records a PaperTrail version on moved applications", :versioning do
        waiting_application.update_columns(updated_at: 2.days.ago)

        freeze_time do
          expect { resolve }.to change { waiting_application.versions.where(event: "update").count }.by(1)
          expect(waiting_application.reload.updated_at).to be_within(1.second).of(Time.current)
        end
      end

      it "moves historical applications even if unrelated validations would fail" do
        waiting_application.update_columns(funded_place: true, funding_eligibility: "ineligible")

        expect { resolve }.to change { waiting_application.reload.teacher }.to(existing_teacher)
      end

      it "moves existing participant_id_changes and records a new one for the merge" do
        resolve

        expect(existing_teacher.participant_id_changes.reload).to contain_exactly(
          prior_id_change,
          an_object_having_attributes(from_participant_id: teacher.ecf_id, to_participant_id: existing_teacher.ecf_id),
        )
      end

      it "destroys the absorbed teacher and its TrnRequest, keeping a destroy version", :versioning do
        expect { resolve }.to change { PaperTrail::Version.where(item_type: "Teacher", item_id: teacher.id, event: "destroy").count }.by(1)
        expect(Teacher).not_to exist(teacher.id)
        expect(TrnRequest).not_to exist(trn_request.id)
      end

      it "surfaces the surviving teacher in Participants::Query updated_since" do
        existing_teacher.update_columns(significantly_updated_at: 2.days.ago)
        existing_application.update_columns(updated_at: 2.days.ago)
        waiting_application.update_columns(updated_at: 2.days.ago)

        resolve

        expect(Participants::Query.new(updated_since: 1.minute.ago).participants).to include(existing_teacher)
      end

      context "when both teachers have applications with no course_cohort" do
        before do
          existing_application.update_columns(course_cohort_id: nil)
          waiting_application.update_columns(course_cohort_id: nil)
        end

        it "does not treat nil course_cohort_id values as a clash" do
          expect(resolve).to have_attributes(status: :merged, teacher: existing_teacher)
          expect(waiting_application.reload.teacher).to eq(existing_teacher)
        end
      end

      context "when the waiting teacher has no applications and no TrnRequest" do
        let(:waiting_application) { nil }
        let(:trn_request) { nil }

        it "merges into the existing teacher and destroys the absorbed teacher" do
          expect(resolve).to have_attributes(status: :merged, teacher: existing_teacher)
          expect(Teacher).not_to exist(teacher.id)
          expect(existing_teacher.participant_id_changes.reload).to include(
            an_object_having_attributes(from_participant_id: teacher.ecf_id, to_participant_id: existing_teacher.ecf_id),
          )
        end
      end
    end

    shared_examples "a course and cohort clash" do |existing_status|
      let(:course_cohort) { create(:course_cohort) }
      let!(:existing_application) { create(:application, existing_status, teacher: existing_teacher, course_cohort:) }
      let!(:waiting_application) { create(:application, :pending, teacher:, course_cohort:) }

      it "returns a course_cohort_clash failure" do
        expect(resolve).to have_attributes(
          status: :course_cohort_clash,
          teacher:,
          message: "Both teachers have an application for the same course and cohort",
          failed?: true,
        )
      end

      it "leaves both teachers, their applications, and the TRN request unchanged" do
        resolve

        expect(teacher.reload.trn).to be_nil
        expect(trn_request.reload).not_to be_completed
        expect(waiting_application.reload.teacher).to eq(teacher)
        expect(existing_application.reload.teacher).to eq(existing_teacher)
        expect(existing_teacher.participant_id_changes.reload).to be_empty
      end
    end

    context "and both teachers applied for the same course and cohort" do
      it_behaves_like "a course and cohort clash", :accepted
    end

    context "and the overlapping application is rejected" do
      it_behaves_like "a course and cohort clash", :rejected
    end
  end

  context "when more than one active teacher already holds the TRN" do
    let!(:first_existing_teacher) { create(:teacher, trn:) }
    let!(:second_existing_teacher) { create(:teacher, trn:) }

    it "returns a multiple_teachers_with_trn failure" do
      expect(resolve).to have_attributes(
        status: :multiple_teachers_with_trn,
        teacher:,
        message: "Multiple active teachers already hold this TRN",
        failed?: true,
      )
    end

    it "leaves all teachers and the TRN request unchanged" do
      resolve

      expect(teacher.reload.trn).to be_nil
      expect(trn_request.reload).not_to be_completed
      expect(Teacher).to exist(first_existing_teacher.id)
      expect(Teacher).to exist(second_existing_teacher.id)
    end
  end
end
