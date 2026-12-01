require "rails_helper"

RSpec.describe Institution do
  describe "#country_long_name" do
    subject(:institution) { build(:institution, alpha3_country_code:) }

    context "with a recognized country code" do
      let(:alpha3_country_code) { "GBR" }

      it "returns the ISO short name to preserve the API value" do
        expect(institution.country_long_name).to eq("United Kingdom of Great Britain and Northern Ireland")
      end
    end

    context "without a country code" do
      let(:alpha3_country_code) { nil }

      it { expect(institution.country_long_name).to be_nil }
    end
  end

  describe "#within_the_uk?" do
    subject(:institution) { build(:institution, alpha3_country_code:) }

    %w[GBR JEY GGY IMN].each do |country_code|
      context "with country code #{country_code}" do
        let(:alpha3_country_code) { country_code }

        it { is_expected.to be_within_the_uk }
      end
    end

    context "with another country code" do
      let(:alpha3_country_code) { "ESP" }

      it { is_expected.not_to be_within_the_uk }
    end
  end

  describe ".not_in_england" do
    let!(:wales) { create(:institution, :in_wales) }
    let!(:unknown_country) { create(:institution, :not_in_england) }
    let!(:overseas) { create(:institution, alpha3_country_code: "ESP", subdivision_code: nil) }

    before { create(:institution) }

    it "returns institutions that are not in England, including those without a country" do
      expect(described_class.not_in_england).to contain_exactly(wales, unknown_country, overseas)
    end
  end

  describe "#eligible_establishment?" do
    it { expect(build(:institution)).to be_eligible_establishment }
    it { expect(build(:institution, :ineligible_establishment_type)).not_to be_eligible_establishment }
    it { expect(build(:institution, :for_private_childcare_provider)).not_to be_eligible_establishment }
  end

  describe "#ukprn" do
    it "returns the stored ukprn" do
      expect(build(:institution, ukprn: "10079319").ukprn).to eq("10079319")
    end

    it "returns the reference number for a local authority" do
      institution = build(:institution, :for_local_authority, institution_reference_number: "LA1", ukprn: nil)

      expect(institution.ukprn).to eq("LA1")
    end
  end

  describe ".search" do
    context "when searching by name" do
      before { create(:institution, name: "a school") }

      it "returns institutions matching the name" do
        expect(described_class.search("a school").count).to be(1)
      end
    end

    context "when searching with a blank term" do
      before { create(:institution, name: "a school") }

      it "returns no results" do
        expect(described_class.search("").count).to be(0)
        expect(described_class.search(nil).count).to be(0)
        expect(described_class.search("   ").count).to be(0)
      end
    end

    context "when searching by postcode" do
      before { create(:institution, postcode: "AB12 3CD") }

      it "returns institutions matching the postcode" do
        expect(described_class.search("AB12 3CD").count).to be(1)
      end
    end

    context "when searching by postcode without spaces" do
      before { create(:institution, postcode_without_spaces: "AB123CD") }

      it "returns institutions matching the postcode without spaces" do
        expect(described_class.search("AB123CD").count).to be(1)
      end
    end

    context "when searching by URN" do
      before { create(:institution, institution_reference_number: "123456") }

      it "returns institutions matching the URN" do
        expect(described_class.search("123456").count).to be(1)
      end
    end

    context "when regarding apostrophes" do
      before { create(:institution, name: "andrew's", postcode: "NW5") }

      it "can find with apostrophe" do
        expect(described_class.search("andrew's").count).to be(1)
      end

      it "can find without apostrophe" do
        expect(described_class.search("andrews").count).to be(1)
      end

      it "can find partial match" do
        expect(described_class.search("andrew").count).to be(1)
      end

      it "can return no matches" do
        expect(described_class.search("bob").count).to be(0)
      end
    end

    context "when regarding hyphen" do
      before { create(:institution, name: "mary-anne") }

      it "can find with hyphen" do
        expect(described_class.search("mary-anne").count).to be(1)
      end

      it "can find without hyphen" do
        expect(described_class.search("mary anne").count).to be(1)
      end

      it "can find partial match" do
        expect(described_class.search("mary").count).to be(1)
      end
    end

    context "when synonym searching: st and saint" do
      let(:st_school) { create(:institution, name: "St Mary's Catholic Primary School") }
      let(:saint_school) { create(:institution, name: "Saint Mary's College") }
      let(:school_containing_st) { create(:institution, name: "Some Firsaint School") }

      before do
        st_school
        saint_school
        school_containing_st
      end

      it "can find 'saint' when searching for 'st'" do
        expect(described_class.search("st mary")).to include(st_school, saint_school)
      end

      it "can find 'st' when searching for 'saint'" do
        expect(described_class.search("saint mary")).to include(st_school, saint_school)
      end

      it "does not return matches where 'st' is not a whole word" do
        expect(described_class.search("some first")).not_to include(school_containing_st)
      end
    end
  end
end
