require "rails_helper"

RSpec.describe API::V2::Declarations::Create do
  let(:lead_provider) { create(:lead_provider) }
  let(:course_cohort) { create(:course_cohort, lead_provider:) }
  let!(:application) { create(:application, :started, course_cohort:, lead_provider:) }
  let(:partner) { create(:delivery_partner, lead_providers: { course_cohort.cohort => lead_provider }) }
  let(:type) { "retained" }
  let(:delivery_partners) { [partner.ecf_id] }
  let(:service) { described_class.new(application:, type:, delivery_partners:) }

  describe "#call" do
    context "when the course has no retained milestone" do
      it "fails without creating a declaration" do
        expect { service.call }.not_to change(Declaration, :count)
        expect(service.errors).not_to be_empty
      end
    end

    context "when delivery partners are not a list of ids" do
      let(:delivery_partners) { "abc" }

      it "reports the invalid list and creates nothing" do
        expect { service.call }.not_to change(Declaration, :count)
        expect(service.errors.full_messages).to include(I18n.t(:invalid_delivery_partners))
      end
    end

    context "when every retained milestone already has an active declaration" do
      before do
        create(:milestone, course: course_cohort.course, declaration_type: "retained-1")
        create(:declaration, application:, declaration_type: "retained-1")
        travel_to(Time.current)
      end

      it "fails without creating a declaration" do
        expect { service.call }.not_to change(Declaration, :count)
      end
    end
  end
end
