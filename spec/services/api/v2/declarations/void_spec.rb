require "rails_helper"

RSpec.describe API::V2::Declarations::Void do
  let(:application) { create(:application, status: Application::STARTED) }
  let(:declaration) { create(:declaration, :eligible, application:, lead_provider: application.lead_provider) }

  it "voids an eligible declaration" do
    expect(described_class.new(declaration:, reason: "duplicate").call).to be(true)
    expect(declaration.reload).to be_voided_state
  end

  it "claws back a paid declaration" do
    paid = create(:declaration, :paid, application:, lead_provider: application.lead_provider)

    expect { described_class.new(declaration: paid, reason: "declaration_error").call }.to change(ClawbackDeclaration, :count).by(1)
  end

  it "reports an already voided declaration" do
    described_class.new(declaration:, reason: "duplicate").call
    service = described_class.new(declaration:, reason: "duplicate")

    expect([service.call, service.errors.full_messages]).to match([false, include("This declaration has already been voided.")])
  end

  it "rejects a clawback declaration without raising" do
    paid = create(:declaration, :paid, application:, lead_provider: application.lead_provider)
    paid.clawback!
    service = described_class.new(declaration: paid.clawback_declaration, reason: "duplicate")

    expect([service.call, service.errors.full_messages]).to eq([false, ["A clawback declaration cannot be voided"]])
  end

  [nil, 1, "", " ", "other"].each do |reason|
    it "rejects reason #{reason.inspect[0, 10]}" do
      expect(described_class.new(declaration:, reason:).call).to be(false)
    end
  end
end
