require "rails_helper"

RSpec.describe Course do
  subject { build(:course) }

  describe "relationships" do
    it { is_expected.to have_many(:milestones) }
    it { is_expected.to have_many(:delivery_partnerships).dependent(:destroy) }
    it { is_expected.to have_many(:delivery_partners).through(:active_delivery_partnerships) }
    it { is_expected.to have_many(:course_cohorts) }
    it { is_expected.to have_many(:course_cohort_providers).through(:course_cohorts) }
    it { is_expected.to have_many(:registration_periods).through(:course_cohorts) }
    it { is_expected.to have_many(:applications).through(:course_cohorts) }
    it { is_expected.to have_many(:contract_years) }
    it { is_expected.to have_many(:lead_provider_profiles) }
    it { is_expected.to have_many(:lead_providers).through(:lead_provider_profiles) }
    it { is_expected.to have_many(:course_uplift_institutions).dependent(:destroy) }
    it { is_expected.to have_many(:uplift_institutions).through(:course_uplift_institutions).source(:institution) }
  end

  describe "#uplift_incentive?" do
    subject(:course) { create(:course) }

    it { is_expected.not_to be_uplift_incentive }

    context "when the course has uplift institutions" do
      before { create(:course_uplift_institution, course:) }

      it { is_expected.to be_uplift_incentive }
    end
  end

  describe "#uplift_institution?" do
    subject(:course) { create(:course) }

    let(:institution) { create(:institution) }

    before { create(:course_uplift_institution, course:, institution:) }

    it "is true for an uplift institution of the course" do
      expect(course.uplift_institution?(institution)).to be(true)
    end

    it "is false for another institution" do
      expect(course.uplift_institution?(create(:institution))).to be(false)
    end

    it "is false without an institution" do
      expect(course.uplift_institution?(nil)).to be(false)
    end
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_uniqueness_of(:identifier).with_message("Identifier already exists, enter a unique one") }
    it { is_expected.to validate_uniqueness_of(:ecf_id).case_insensitive.with_message("ECF ID must be unique").allow_nil }
  end

  describe "defaults" do
    subject(:course) { described_class.create!(name:, identifier:, short_code:) }

    let(:name) { "My Course" }
    let(:identifier) { nil }
    let(:short_code) { nil }

    it "sets the identifier from the name on create when blank" do
      expect(course.identifier).to eq("my-course")
    end

    context "when an identifier is supplied" do
      let(:identifier) { "custom-course" }

      it "does not overwrite it" do
        expect(course.identifier).to eq("custom-course")
      end
    end

    it "sets the short code from the name on create when blank" do
      expect(course.short_code).to eq("NPDMYC")
    end

    context "when a short code is supplied" do
      let(:short_code) { "CUSTOM" }

      it "does not overwrite it" do
        expect(course.short_code).to eq("CUSTOM")
      end
    end
  end
end
