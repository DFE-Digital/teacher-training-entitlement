# frozen_string_literal: true

require "rails_helper"

RSpec.describe Applications::ChangeCohort, type: :service do
  let(:override_declarations_check) { false }
  let(:error_message_path) { "activemodel.errors.models.applications/change_cohort.attributes.base" }
  let(:current_cohort) { create(:cohort, registration_starts_at: Date.new(2025, 4, 1)) }
  let(:new_cohort) { current_cohort }
  let(:course_cohort) { create(:course_cohort, registration_period: current_cohort) }
  let(:application) { create(:application, course_cohort:) }

  subject(:service) { described_class.new(application:, new_cohort:, override_declarations_check:) }

  before do
    create(:course_cohort, course: application.course, registration_period: new_cohort)
  end

  describe "validation" do
    context "when the new cohort start_year is the same" do
      let(:new_cohort) { create(:cohort, registration_starts_at: Date.new(2025, 4, 1)) }

      it do
        expect(subject).not_to be_valid
        expect(subject).to have_error(:base, I18n.t("#{error_message_path}.must_be_different"))
      end
    end

    context "when the new cohort start_year is different" do
      let(:new_cohort) { create(:cohort, registration_starts_at: Date.new(2026, 4, 1)) }

      it do
        expect(subject).to be_valid
      end
    end

    context "when the user already has an application in the new cohort" do
      let(:new_cohort) { create(:cohort, registration_starts_at: Date.new(2026, 4, 1)) }
      let(:existing_application) do
        create(:application, teacher: application.teacher, course_cohort: service.course_cohort)
      end

      before do
        existing_application
        subject.call
      end

      it do
        expect(subject).not_to be_valid
        expect(subject).to have_error(:base, I18n.t("#{error_message_path}.application_already_exists"))
        expect(application.reload.course_cohort).to eq(course_cohort)
      end
    end

    context "when the application has declarations" do
      let(:new_cohort) { create(:cohort, registration_starts_at: Date.new(2026, 4, 1)) }
      let(:application) { create(:application, :with_declaration, course_cohort:) }

      it do
        expect(subject).not_to be_valid
        expect(subject).to have_error(:base, I18n.t("#{error_message_path}.declarations_present"))
      end

      context "when override_declarations_check is true" do
        let(:override_declarations_check) { true }

        before { subject.call }

        it do
          expect(application.reload.course_cohort.registration_period).to eq(new_cohort)
        end
      end
    end
  end
end
