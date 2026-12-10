require "rails_helper"

RSpec.describe Registrations::Steps::Shared::CheckBoxes do
  let(:answers) { [{ name: "Yes", value: "1" }, { name: "No", value: "2" }] }

  it "accepts selected answers configured for the step" do
    step = described_class.new(answers:, multiple_answers: true, step_answer: %w[1 2])

    expect(step).to be_valid
  end

  it "rejects a submitted answer that is not configured for the step" do
    step = described_class.new(answers:, step_answer: "3")

    expect(step).not_to be_valid
    expect(step.errors[:step_answer]).to eq(["Select a valid answer"])
  end

  it "treats the generated unchecked value as unanswered when an answer is required" do
    step = described_class.new(
      answers: [{ name: "Agree", value: "1" }],
      requires_answer: true,
      required_answer_message: "You must agree",
      step_answer: "0",
    )

    expect(step).not_to be_valid
    expect(step.errors[:step_answer]).to eq(["You must agree"])
  end
end
