require "rails_helper"

RSpec.describe Registrations::Steps::Shared::RadioButtons do
  let(:answers) { [{ name: "Yes", value: "1" }, { name: "No", value: "2" }] }

  it "accepts an answer configured for the step" do
    step = described_class.new(answers:, step_answer: "1")

    expect(step).to be_valid
  end

  it "rejects an answer not configured for the step" do
    step = described_class.new(answers:, step_answer: "3")

    expect(step).not_to be_valid
    expect(step.errors[:step_answer]).to eq(["Select a valid answer"])
  end
end
