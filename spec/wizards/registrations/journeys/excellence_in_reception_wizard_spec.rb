require "rails_helper"

RSpec.describe Registrations::Journeys::ExcellenceInReceptionWizard do
  describe "choose-your-provider step" do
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
      create(:contract_year, :generic, course:, lead_provider: unavailable_provider)
    end

    it "offers providers delivering the selected course cohort as enabled options" do
      enabled_answers = wizard.current_step.answers.reject { |answer| answer[:disabled] }

      expect(enabled_answers.map { |answer| answer.fetch(:value) })
        .to contain_exactly(selected_provider.id.to_s, other_provider.id.to_s)
    end

    it "shows other course providers as disabled options with an explanation" do
      unavailable_answer = wizard.current_step.answers.find { |answer| answer[:value] == unavailable_provider.id.to_s }

      expect(unavailable_answer).to include(
        name: unavailable_provider.name,
        disabled: true,
        hint: "This provider is not delivering the course start date you've selected - please go back if you wish to train with this provider",
      )
    end

    it "rejects a submitted answer for a disabled provider" do
      step = wizard.current_step
      step.step_answer = unavailable_provider.id.to_s

      expect(step).not_to be_valid
      expect(step.errors[:step_answer]).to eq(["Select a valid answer"])
    end
  end
end
