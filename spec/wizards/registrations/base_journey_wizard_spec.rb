require "rails_helper"

module BaseJourneyWizardSpecSupport
  class StaticStep
    include DfE::Wizard::Step

    attribute :static_answer, :string

    def self.permitted_params = %i[static_answer]
  end

  class RecordServiceCall
    def initialize(wizard:)
      @wizard = wizard
    end

    def call
      @wizard.state_store.write("service_was_called" => true)
    end
  end

  class Wizard < Registrations::BaseJourneyWizard
    configure_step :start,
                   title: ->(wizard) { wizard.course.name },
                   answer_key: :start_answer,
                   requires_answer: true,
                   requires_authentication: false,
                   answers: [{ name: "Yes", value: "yes" }, { name: "No", value: "no" }],
                   clear_keys_on_change: %i[dependent_answer],
                   services: [{ class_name: ->(_wizard) { RecordServiceCall }, execute_point: :after_update }]

    configure_step :institution, answer_key: :institution_id
    configure_step :some_other_things,
                   answer_key: :some_other_things,
                   requires_answer: true,
                   answers: [{ name: "Aaa", value: "aaa" }, { name: "Bbb", value: "bbb" }]
    configure_step :clear_answer,
                   answer_key: :clear_answer,
                   clear_answer_before_show: true,
                   answers: [{ name: "Agree", value: "1" }]

    def steps_processor
      @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
        graph.add_node :start, Registrations::Steps::Shared::RadioButtons
        graph.add_node :some_other_things, Registrations::Steps::Shared::CheckBoxes
        graph.add_node :static, BaseJourneyWizardSpecSupport::StaticStep
        graph.add_node :institution, Registrations::Steps::Shared::ChooseInstitution
        graph.add_node :unconfigured, Registrations::Steps::Shared::Plain
        graph.add_node :clear_answer, Registrations::Steps::Shared::CheckBoxes
        graph.root :start
        graph.add_edge from: :start, to: :static
        graph.add_edge from: :static, to: :institution
        graph.add_edge from: :institution, to: :unconfigured
        graph.add_edge from: :unconfigured, to: :some_other_things
        graph.add_edge from: :some_other_things, to: :clear_answer
      end
    end

  protected

    def state_keys_to_preserve_on_entry
      [:preserved_answer]
    end
  end
end

RSpec.describe Registrations::BaseJourneyWizard do
  let(:course) { build(:course, identifier: "test-course", name: "Test course") }
  let(:current_teacher) { build(:teacher) }
  let(:session) { {} }
  let(:wizard) do
    BaseJourneyWizardSpecSupport::Wizard.new(
      session:,
      course:,
      current_teacher:,
      current_step:,
      current_step_params:,
    )
  end
  let(:current_step) { :start }
  let(:current_step_params) { {} }

  describe "initialization and step configuration" do
    it "keeps the course and current teacher and derives the journey slug from the course" do
      expect([wizard.course, wizard.current_teacher, wizard.journey_slug]).to eq(
        [course, current_teacher, "test-course"],
      )
    end

    it "evaluates configured values against the wizard when hydrating a shared step" do
      expect(wizard.current_step.title).to eq("Test course")
    end

    it "uses configured authentication requirements for shared steps" do
      expect(wizard.step_requires_authentication?).to be false
    end

    context "when the current step does not define an authentication requirement" do
      let(:current_step) { :static }

      it "requires authentication" do
        expect(wizard.step_requires_authentication?).to be true
      end
    end

    it "raises when a shared step has no configuration" do
      expect { wizard.step(:unconfigured) }
        .to raise_error(ArgumentError, "Missing configuration for shared step `unconfigured'")
    end
  end

  describe "configuration from a shared wizard" do
    let(:wizard) { Registrations::Journeys::CommonCourseWizard.new(session:, course:) }

    it "configures shared steps supplied by the composed wizard" do
      expect(wizard.step(:placeholder).title).to eq("Placeholder for funding eligibility")
    end
  end

  describe "#prepare_for_entry!" do
    let(:session) do
      { registrations: { "preserved_answer" => "keep", "stale_answer" => "clear" } }
    end

    it "clears journey state except keys the wizard preserves" do
      wizard.prepare_for_entry!

      expect(wizard.state_store.read).to eq("preserved_answer" => "keep")
    end
  end

  describe "#before_show!" do
    let(:current_step) { :clear_answer }
    let(:session) { { registrations: { "clear_answer" => "1", "unrelated_answer" => "keep" } } }

    it "clears the configured answer from the state store and current step" do
      expect(wizard.current_step.step_answer).to eq("1")

      wizard.before_show!

      expect(wizard.state_store.read).to eq("unrelated_answer" => "keep")
      expect(wizard.current_step.step_answer).to be_nil
    end
  end

  describe "#save_current_step" do
    let(:session) do
      { registrations: { "start_answer" => "yes", "dependent_answer" => "old", "unrelated_answer" => "keep" } }
    end
    let(:current_step_params) { { start: { step_answer: submitted_answer } } }
    let(:submitted_answer) { "no" }

    it "saves a valid shared step and clears configured dependent state when the answer changes" do
      expect(wizard.save_current_step).to be true

      expect(wizard.state_store.read).to eq("start_answer" => "no", "unrelated_answer" => "keep")
    end

    context "when the answer has not changed" do
      let(:submitted_answer) { "yes" }

      it "keeps dependent state" do
        expect(wizard.save_current_step).to be true

        expect(wizard.state_store.read).to include("dependent_answer" => "old")
      end
    end

    context "when the step is invalid" do
      let(:submitted_answer) { "" }

      it "does not clear state" do
        expect(wizard.save_current_step).to be false

        expect(wizard.state_store.read).to include("dependent_answer" => "old")
      end
    end

    context "when the current step is a checkbox step" do
      let(:current_step) { :some_other_things }
      let(:current_step_params) do
        ActionController::Parameters.new(some_other_things: { step_answer: ["", "aaa", "bbb"] })
      end

      it "saves all selected answers in the state store" do
        expect(wizard.save_current_step).to be true
        expect(wizard.state_store.read).to include("some_other_things" => %w[aaa bbb])
      end
    end
  end

  describe "step data and permitted parameters" do
    let(:session) do
      { registrations: { "start_answer" => "saved", "static_answer" => "stored" } }
    end

    it "maps stored shared-step values back to the generic step_answer field" do
      expect(wizard.raw_step_data(:start)).to eq("step_answer" => "saved")
    end

    it "uses the step class data for non-shared steps" do
      expect(wizard.raw_step_data(:static)).to eq(static_answer: "stored")
    end

    it "permits only the generic answer for shared steps" do
      expect(wizard.permitted_params).to eq([:step_answer])
    end

    context "when the shared step selects an institution" do
      let(:current_step) { :institution }

      it "also permits the institution search field" do
        expect(wizard.permitted_params).to eq(%i[step_answer no_js_institution_search])
      end
    end

    context "when the step is not shared" do
      let(:current_step) { :static }
      let(:current_step_params) do
        ActionController::Parameters.new(static: { static_answer: "submitted", unpermitted: "ignored" })
      end

      it "uses the step class permitted parameters" do
        expect(wizard.permitted_params).to eq(%i[static_answer])
        expect(wizard.current_step_params.to_h).to eq("static_answer" => "submitted")
      end
    end
  end

  describe "#current_step_params" do
    context "when the current step is not shared" do
      let(:current_step) { :static }
      let(:current_step_params) { { static: { static_answer: "answer", step_answer: "ignored" } } }

      it "removes the generic answer key" do
        expect(wizard.current_step_params).to eq(static_answer: "answer")
      end
    end

    context "when the current step is shared" do
      let(:current_step_params) do
        ActionController::Parameters.new(start: { step_answer: "answer", unpermitted: "ignored" })
      end

      it "permits the generic answer and removes other submitted parameters" do
        expect(wizard.current_step_params.to_h).to eq("step_answer" => "answer")
      end
    end
  end

  describe "#route_strategy" do
    it "builds registration URLs from the journey slug and step id" do
      expect(wizard.route_strategy.resolve(step_id: :course_start_date)).to eq("/registrations/test-course/course-start-date")
    end
  end

  describe "#execute_services" do
    it "runs only services configured for the requested execution point" do
      wizard.execute_services(execute_point: :before_show)
      expect(wizard.state_store.read).not_to have_key("service_was_called")

      wizard.execute_services(execute_point: :after_update)
      expect(wizard.state_store.read).to include("service_was_called" => true)
    end
  end
end
