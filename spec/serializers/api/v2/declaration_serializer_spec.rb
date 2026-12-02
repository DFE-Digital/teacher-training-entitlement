require "rails_helper"

RSpec.describe API::V2::DeclarationSerializer do
  let(:lead_provider) { create(:lead_provider) }
  let(:paid_declaration) { create(:declaration, :paid, lead_provider:) }
  let(:application) { paid_declaration.application }
  let(:application_presenter) { API::V2::ApplicationPresenter.new(application.current_application_lead_provider) }

  def serialize(declaration, include: [])
    presenter = API::V2::DeclarationPresenter.new(declaration, application: application_presenter)
    described_class.new(presenter, include:).serializable_hash
  end

  describe "statement" do
    let(:hash) { serialize(paid_declaration, include: %i[statement]) }

    it "links the statement relationship" do
      expect(hash.dig(:data, :relationships, :statement, :data)).to eq(id: paid_declaration.statement.ecf_id, type: :statement)
    end

    it "includes the statement with its attributes" do
      statement = paid_declaration.statement

      expect(hash[:included].first).to include(
        id: statement.ecf_id,
        type: :statement,
        attributes: { academic_year: statement.academic_year, state: statement.state },
      )
    end
  end

  describe "clawback_declaration" do
    let(:clawback) { paid_declaration.clawback_declaration }
    let(:hash) { serialize(paid_declaration, include: %i[clawback_declaration]) }

    before { paid_declaration.clawback! }

    it "links the clawback relationship" do
      expect(hash.dig(:data, :relationships, :clawback_declaration, :data)).to eq(id: clawback.ecf_id, type: :declaration)
    end

    it "includes the clawback declaration" do
      expect(hash[:included].map { _1[:id] }).to eq([clawback.ecf_id])
    end
  end

  describe "paid_declaration" do
    let(:clawback) { paid_declaration.clawback_declaration }
    let(:hash) { serialize(clawback, include: %i[paid_declaration]) }

    before { paid_declaration.clawback! }

    it "links the paid relationship" do
      expect(hash.dig(:data, :relationships, :paid_declaration, :data)).to eq(id: paid_declaration.ecf_id, type: :declaration)
    end

    it "includes the paid declaration" do
      expect(hash[:included].map { _1[:id] }).to eq([paid_declaration.ecf_id])
    end
  end

  describe "without links" do
    let(:declaration) { create(:declaration, lead_provider:) }
    let(:application) { declaration.application }

    it "has empty clawback and paid relationships" do
      relationships = serialize(declaration).dig(:data, :relationships)

      expect([relationships[:clawback_declaration][:data], relationships[:paid_declaration][:data]]).to eq([nil, nil])
    end
  end
end
