require "rails_helper"

RSpec.describe Registrations::Journeys::ExcellenceInReceptionWizard do
  describe "the choose your provider step" do
    let(:course) { create(:course, :npd_eirt) }
    let(:course_cohort) { course.course_cohorts.first }
    let(:selected_provider) { create(:lead_provider, name: "Selected provider") }
    let(:other_provider) { create(:lead_provider, name: "Other provider") }
    let(:unavailable_provider) { create(:lead_provider, name: "Unavailable provider") }
    let(:wizard) do
      described_class.new(
        session: { registrations: { "course_cohort_ecf_id" => course_cohort.ecf_id } },
        current_step: :choose_your_provider,
      )
    end

    before do
      course_cohort.course_cohort_providers.destroy_all
      create(:course_cohort_provider, course_cohort:, lead_provider: selected_provider)
      create(:course_cohort_provider, course_cohort:, lead_provider: other_provider)
    end

    it "offers only providers available for the selected course cohort" do
      expect(wizard.current_step.answers.map { |answer| answer.fetch("value") })
        .to contain_exactly(selected_provider.id.to_s, other_provider.id.to_s)
      expect(wizard.current_step.answers.map { |answer| answer.fetch("value") }).not_to include(unavailable_provider.id.to_s)
    end
  end
end
