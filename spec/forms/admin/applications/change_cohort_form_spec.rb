# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Applications::ChangeCohortForm, type: :model do
  subject(:service) { described_class.new(application:, course_cohort_id:) }

  let(:application) { create(:application, course_cohort:) }
  let(:course_cohort) { create(:course_cohort, registration_period: create(:cohort, registration_starts_at: Date.new(2021, 4, 1))) }
  let(:course) { course_cohort.course }
  let(:new_cohort) { create(:cohort, registration_starts_at: Date.new(2025, 4, 1)) }
  let(:new_course_cohort) { create(:course_cohort, course:, registration_period: new_cohort) }
  let(:course_cohort_id) { new_course_cohort.id }

  describe "validation" do
    it { is_expected.to validate_presence_of(:course_cohort_id).with_message "Choose a cohort" }
  end

  describe "#cohort_options" do
    let(:cohort_2022) { create(:cohort, registration_starts_at: Date.new(2022, 4, 1)) }
    let(:cohort_2023) { create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) }
    let(:cohort_2024) { create(:cohort, registration_starts_at: Date.new(2024, 4, 1)) }

    before do
      create(:course_cohort, course:, registration_period: cohort_2022)
      create(:course_cohort, course:, registration_period: cohort_2023)
    end

    it "includes all cohorts except the application's current cohort" do
      expect(service.course_cohort_options.map(&:id).sort).to eq(course.course_cohorts.map(&:id).excluding(application.course_cohort_id).sort)
    end
  end

  describe "#disabled_cohort_ids" do
    it "returns the IDs of cohorts the user has already applied to" do
      create(:application, teacher: application.teacher, course_cohort: new_course_cohort)

      expect(service.disabled_cohort_ids).to include(new_course_cohort.id)
    end

    it "does not include the current application's cohort ID" do
      expect(service.disabled_cohort_ids).not_to include(application.course_cohort_id)
    end
  end
end
