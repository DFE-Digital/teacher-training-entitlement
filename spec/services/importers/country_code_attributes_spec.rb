require "rails_helper"

RSpec.describe Importers::CountryCodeAttributes do
  describe ".country_code_attributes_for" do
    subject(:attributes) do
      described_class.country_code_attributes_for(institution_type:, establishment_type_code:, la_code:)
    end

    let(:institution_type) { Institution::STATE_FUNDED }
    let(:establishment_type_code) { "1" }
    let(:la_code) { "201" }

    context "with a school" do
      it { is_expected.to eq(alpha3_country_code: "GBR", subdivision_code: "ENG") }

      context "when the school is in Wales" do
        let(:establishment_type_code) { "30" }

        it { is_expected.to eq(alpha3_country_code: "GBR", subdivision_code: "WLS") }
      end

      context "when the school is overseas" do
        let(:la_code) { "704" }

        it { is_expected.to eq(alpha3_country_code: nil, subdivision_code: nil) }
      end

      context "when the establishment type code is an integer" do
        let(:establishment_type_code) { 30 }

        it { is_expected.to eq(alpha3_country_code: "GBR", subdivision_code: "WLS") }
      end

      context "when the institution type is a non state funded GIAS type" do
        let(:institution_type) { Institution::FURTHER_EDUCATION }

        it { is_expected.to eq(alpha3_country_code: "GBR", subdivision_code: "ENG") }
      end
    end

    context "with a private childcare provider" do
      let(:institution_type) { Institution::PRIVATE_CHILDCARE_PROVIDER }
      let(:establishment_type_code) { nil }
      let(:la_code) { nil }

      it { is_expected.to eq(alpha3_country_code: "GBR", subdivision_code: "ENG") }
    end

    context "with a local authority" do
      let(:institution_type) { Institution::LOCAL_AUTHORITY }
      let(:establishment_type_code) { nil }
      let(:la_code) { nil }

      it { is_expected.to eq(alpha3_country_code: "GBR", subdivision_code: "ENG") }
    end

    context "without an institution type" do
      let(:institution_type) { nil }

      it { is_expected.to eq(alpha3_country_code: nil, subdivision_code: nil) }
    end
  end
end
