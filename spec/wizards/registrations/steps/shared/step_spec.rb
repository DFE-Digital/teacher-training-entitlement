require "rails_helper"

RSpec.describe Registrations::Steps::Shared::Step do
  let(:wizard) { Registrations::Journeys::CourseSelectionWizard.new(session:, current_step: :courses) }
  let(:session) { {} }
  let(:step) { described_class.new(**attributes).tap { |shared_step| shared_step.wizard = wizard } }
  let(:attributes) { {} }

  describe ".permitted_params" do
    it "permits the generic step answer" do
      expect(described_class.permitted_params).to eq([:step_answer])
    end
  end

  describe "authentication" do
    it "requires authentication by default" do
      expect(step.requires_authentication?).to be true
    end

    context "when authentication is not required" do
      let(:attributes) { { requires_authentication: false } }

      it "does not require authentication" do
        expect(step.requires_authentication?).to be false
      end
    end
  end

  describe "#clear_answer_before_show" do
    it "defaults to false" do
      expect(step.clear_answer_before_show).to be false
    end

    context "when enabled" do
      let(:attributes) { { clear_answer_before_show: true } }

      it "returns the configured value" do
        expect(step.clear_answer_before_show).to be true
      end
    end
  end

  describe "validation" do
    context "when an answer is required" do
      let(:attributes) { { requires_answer: true } }

      it "adds the default message when the answer is blank" do
        expect(step).not_to be_valid
        expect(step.errors[:step_answer]).to eq(["Select an answer"])
      end

      context "with a custom required message" do
        let(:attributes) { { requires_answer: true, required_answer_message: "Choose one, please" } }

        it "uses the configured message" do
          expect(step).not_to be_valid
          expect(step.errors[:step_answer]).to eq(["Choose one, please"])
        end
      end

      context "when an answer is present" do
        let(:attributes) { { requires_answer: true, step_answer: "yes" } }

        it "is valid" do
          expect(step).to be_valid
        end
      end
    end

    context "when an answer is optional" do
      let(:attributes) { { requires_answer: false } }

      it "is valid with no answer" do
        expect(step).to be_valid
      end
    end
  end

  describe "#serializable_data" do
    context "when there is no answer key" do
      let(:attributes) { { step_answer: "yes" } }

      it "returns no data" do
        expect(step.serializable_data).to eq({})
      end
    end

    context "when there is an answer key" do
      let(:attributes) { { answer_key: :can_share_choices, step_answer: "yes" } }

      it "stores the answer under the configured key" do
        expect(step.serializable_data).to eq("can_share_choices" => "yes")
      end
    end
  end

  describe "#redirect_target" do
    let(:attributes) { { redirect_path: "/registrations/:course_journey_slug" } }

    context "when the state store has the placeholder value" do
      let(:session) { { registrations: { "course_journey_slug" => "npd-send-eip" } } }

      it "substitutes the value into the configured path" do
        expect(step.redirect_target).to eq("/registrations/npd-send-eip")
      end
    end

    it "leaves a placeholder unchanged when the state store has no value" do
      expect(step.redirect_target).to eq("/registrations/:course_journey_slug")
    end

    context "when there is no redirect path" do
      let(:attributes) { {} }

      it "returns nil" do
        expect(step.redirect_target).to be_nil
      end
    end
  end

  describe "#back_link_path" do
    context "when a URL is configured" do
      let(:attributes) { { back_link_url: "/registrations/course-selection/start" } }

      it "returns that URL" do
        expect(step.back_link_path).to eq("/registrations/course-selection/start")
      end
    end

    context "when a step is configured" do
      let(:attributes) { { back_link_step: "start" } }

      it "returns the configured step URL" do
        expect(step.back_link_path).to eq("/registrations/course-selection/start")
      end
    end

    context "when neither a URL nor a step is configured" do
      it "returns the wizard's previous step URL" do
        expect(step.back_link_path).to eq("/registrations/course-selection/start")
      end
    end
  end

  describe "#partial_name" do
    it "derives the shared partial path from the concrete step class" do
      aggregate_failures do
        expect(Registrations::Steps::Shared::RadioButtons.new.partial_name).to eq("shared/radio_buttons")
        expect(Registrations::Steps::Shared::CheckBoxes.new.partial_name).to eq("shared/check_boxes")
        expect(Registrations::Steps::Shared::Plain.new.partial_name).to eq("shared/plain")
        expect(Registrations::Steps::Shared::CheckAnswers.new.partial_name).to eq("shared/check_answers")
        expect(Registrations::Steps::Shared::ChooseInstitution.new.partial_name).to eq("shared/choose_institution")
      end
    end
  end
end
