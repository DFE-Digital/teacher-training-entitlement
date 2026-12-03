require "rails_helper"

RSpec.describe API::V2::DeclarationPresenter do
  describe ".preload" do
    let(:lead_provider) { create(:lead_provider) }
    let(:application) { create(:application, status: Application::STARTED, lead_provider:) }
    let(:declaration) { create(:declaration, :eligible, application:, lead_provider:) }

    it "presents each declaration with the provider's application" do
      presenter = described_class.preload([Declaration.find(declaration.id)], lead_provider:).first

      expect([presenter.id, presenter.application.id]).to eq([declaration.ecf_id, application.ecf_id])
    end

    it "accepts a single declaration" do
      expect(described_class.preload(declaration, lead_provider:).size).to eq(1)
    end

    it "uses the application's effective updated_at from the query" do
      presenter = described_class.preload(declaration, lead_provider:).first

      expect(presenter.application.assignment).to respond_to(:effective_updated_at)
    end
  end
end
