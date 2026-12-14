require "rails_helper"

RSpec.describe Registrations::Steps::Shared::ChooseInstitution do
  let(:submitted_params) { {} }
  let(:wizard) do
    instance_double(Registrations::BaseJourneyWizard, current_step_params: submitted_params)
  end
  let(:step) do
    described_class.new(**attributes).tap do |institution_step|
      institution_step.wizard = wizard
    end
  end
  let(:attributes) { {} }

  describe "#should_re_render_form?" do
    context "when an institution search is submitted without a selection" do
      let(:attributes) do
        { no_js_institution_search: "No matching workplace", step_answer: "stale-institution-id" }
      end

      it "clears any saved answer, adds an error when there are no matches, and returns true" do
        expect(step.should_re_render_form?).to be true

        expect(step.step_answer).to be_nil
        expect(step.errors[:no_js_institution_search]).to eq(
          ["No schools with the name No matching workplace were found, please try again"],
        )
      end
    end

    context "when an institution has been selected" do
      let(:attributes) { { step_answer: "123" } }
      let(:submitted_params) { { step_answer: "123" } }

      it "returns false and keeps the selected institution" do
        expect(step.should_re_render_form?).to be false

        expect(step.step_answer).to eq("123")
      end
    end
  end
end
