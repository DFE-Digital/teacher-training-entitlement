require "rails_helper"

RSpec.describe API::V2::Declarations::ChangeDeliveryPartners do
  let(:declaration) { create(:declaration, :eligible) }
  let(:cohort) { declaration.course_cohort.cohort }
  let(:partner) { create(:delivery_partner, lead_providers: { cohort => declaration.lead_provider }) }

  it "changes the partner" do
    expect(described_class.new(declaration:, delivery_partners: [partner.ecf_id]).call).to be(true)
    expect(declaration.reload.delivery_partners).to eq([partner])
  end

  it "rejects more than two partners" do
    expect(described_class.new(declaration:, delivery_partners: %w[a b c]).call).to be(false)
  end

  it "reports an unknown partner" do
    service = described_class.new(declaration:, delivery_partners: [SecureRandom.uuid])

    expect([service.call, service.errors]).to match([false, be_present])
  end
end
