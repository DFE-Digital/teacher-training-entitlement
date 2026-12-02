require "rails_helper"

RSpec.describe Applications::ChangeAttribute, type: :model do
  subject(:service) { described_class.new(application:, attribute:, funding:, term:, academic_year:) }

  let(:lead_provider) { create(:lead_provider) }
  let(:application) { create(:application, :accepted, :eligible_for_funding, lead_provider:) }
  let(:attribute) { "funding" }
  let(:funding) { false }
  let(:term) { nil }
  let(:academic_year) { nil }

  describe "#call" do
    context "with an unsupported attribute" do
      let(:attribute) { "status" }

      it "returns false" do
        expect(service.call).to be(false)
      end

      it "reports the unsupported attribute" do
        service.call

        expect(service.errors.full_messages.to_sentence).to include("status cannot be changed")
      end
    end

    context "with funding" do
      it "changes the funded place" do
        expect { service.call }.to change { application.reload.funded_place }.from(true).to(false)
      end

      context "when confirmed is missing" do
        let(:funding) { nil }

        it "is invalid and changes nothing" do
          expect { service.call }.not_to(change { application.reload.funded_place })
          expect(service.errors).not_to be_empty
        end
      end
    end

    context "with contract" do
      let(:attribute) { "contract" }
      let(:funding) { nil }
      let(:term) { "spring" }
      let!(:target) do
        create(:course_cohort, course: application.course, cohort: create(:cohort, :next), lead_provider:,
                               term_identifier: "spring", training_starts_at: 1.year.from_now.to_date)
      end

      it "changes the course cohort" do
        expect { service.call }.to change { application.reload.course_cohort }.to(target)
      end

      context "when no contract matches" do
        let(:term) { "summer" }

        it "reports a missing contract once" do
          service.call

          expect(service.errors.map(&:message)).to eq(["No permitted future contract found for the given term and academic_year"])
        end
      end

      context "when the academic year is malformed" do
        let(:academic_year) { "20x7" }

        it "is invalid" do
          expect(service.call).to be(false)
        end
      end
    end
  end
end
