# frozen_string_literal: true

require "rails_helper"

RSpec.describe Declarations::Value do
  subject(:attributes) { described_class.new(application:, milestone:).attributes }

  let(:course_cohort_provider) { create(:course_cohort_provider, teacher_funding:) }
  let(:course_cohort) { course_cohort_provider.course_cohort }
  let(:lead_provider) { course_cohort_provider.lead_provider }
  let(:teacher_funding) { 1000 }
  let(:uplift_eligible) { true }
  let(:uplift_percentage) { 0.1 }
  let(:milestone) { course_milestone(course_cohort.course, :completed) } # pays 40%
  let(:application) do
    create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:, uplift_eligible:)
  end

  before do
    create(:contract_year, :generic, course: course_cohort.course, lead_provider:, uplift_percentage:)
  end

  context "when the application is funding uplift eligible" do
    it "adds the uplift to the contract value" do
      expect(attributes).to eq(contract_value: 400, uplift_value: 40, value: 440)
    end
  end

  context "when the application is not funding uplift eligible" do
    let(:uplift_eligible) { false }

    it "has no uplift" do
      expect(attributes).to eq(contract_value: 400, uplift_value: 0, value: 400)
    end
  end

  context "when the lead provider has no uplift percentage" do
    let(:uplift_percentage) { nil }

    it "has no uplift" do
      expect(attributes).to eq(contract_value: 400, uplift_value: 0, value: 400)
    end
  end

  context "when the values have fractions of a penny" do
    let(:teacher_funding) { 1234.56 }
    let(:uplift_percentage) { 0.125 }

    it "rounds each part to pence" do
      # 1234.56 * 0.4 = 493.824 and 493.82 * 0.125 = 61.7275
      expect(attributes).to eq(contract_value: BigDecimal("493.82"), uplift_value: BigDecimal("61.73"), value: BigDecimal("555.55"))
    end
  end

  context "when the application has no funded place" do
    let(:application) do
      create(:application, :accepted, :without_funded_place, course_cohort:, lead_provider:, uplift_eligible: true)
    end

    it { expect(attributes).to eq(contract_value: 0, uplift_value: 0, value: 0) }
  end

  context "when the milestone has no payment percentage" do
    let(:milestone) { build(:milestone, :completed, course: course_cohort.course, payment_percentage: nil) }

    it { expect(attributes).to eq(contract_value: 0, uplift_value: 0, value: 0) }
  end
end
