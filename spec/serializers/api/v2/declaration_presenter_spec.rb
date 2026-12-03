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

    context "with a transferred declaration and the visibility flag on" do
      let(:new_provider) { create(:lead_provider) }
      let!(:transferred) { create(:declaration, :eligible, application:, lead_provider: new_provider, declaration_type: Milestone::COMPLETED) }

      before do
        application.application_lead_providers.update_all(current: false)
        create(:application_lead_provider, :current, application:, lead_provider: new_provider)
        allow(Feature).to receive(:lp_transferred_declarations_visibility?).and_return(true)
      end

      it "presents declarations returned by Declarations::Query for the provider" do
        [lead_provider, new_provider].each do |provider|
          declarations = Declarations::Query.new(lead_provider: provider, include_transferred_applications: true).declarations.to_a

          expect(described_class.preload(declarations, lead_provider: provider).size).to eq(declarations.size)
        end
      end

      it "raises KeyError for a declaration the provider has no assignment for" do
        expect { described_class.preload([transferred], lead_provider: create(:lead_provider)) }.to raise_error(KeyError)
      end
    end
  end
end
