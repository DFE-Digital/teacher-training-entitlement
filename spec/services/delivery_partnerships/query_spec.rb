require "rails_helper"

RSpec.describe DeliveryPartnerships::Query do
  let(:lead_provider_1) { create(:lead_provider) }
  let(:lead_provider_2) { create(:lead_provider) }
  let(:cohort_21) { create :cohort, registration_starts_at: Date.new(2021, 9, 1) }
  let(:cohort_22) { create :cohort, registration_starts_at: Date.new(2022, 9, 1) }
  let(:cohort_23) { create :cohort, registration_starts_at: Date.new(2023, 9, 1) }
  let(:cohort_21_2) { create :cohort, registration_starts_at: Date.new(2021, 10, 1) }
  let(:course_cohort_21) { create(:course_cohort, registration_period: cohort_21, course: create(:course), lead_provider: lead_provider_1) }
  let(:course_cohort_22) { create(:course_cohort, registration_period: cohort_22, course: create(:course), lead_provider: lead_provider_1) }
  let(:course_cohort_23) { create(:course_cohort, registration_period: cohort_23, course: create(:course), lead_provider: lead_provider_1) }
  let(:sort) { nil }

  subject(:query) { described_class.new(lead_provider: lead_provider_1, sort: sort) }

  describe "#delivery_partners" do
    let!(:delivery_partner_1) { create :delivery_partner, name: "z", lead_providers: { course_cohort_21 => lead_provider_1 }, created_at: 2.minutes.ago }
    let!(:delivery_partner_2) { create :delivery_partner, name: "a", lead_providers: { course_cohort_21 => lead_provider_1, course_cohort_22 => lead_provider_1 }, created_at: 1.minute.ago }
    let!(:delivery_partner_other_lead_provider) { create :delivery_partner, lead_providers: { course_cohort_21 => lead_provider_2 }, created_at: 1.minute.ago }
    let!(:delivery_partner_an_hour_ago) { create :delivery_partner, name: "c", lead_providers: { course_cohort_23 => lead_provider_1 }, created_at: 1.hour.ago }

    it "returns delivery partners for the specified lead provider, ordered by name" do
      expect(query.delivery_partners).to eq([delivery_partner_2, delivery_partner_an_hour_ago, delivery_partner_1])
    end

    context "when a partnership is archived" do
      before { delivery_partner_1.delivery_partnerships.each(&:archive!) }

      it "excludes the delivery partner" do
        expect(query.delivery_partners).to eq([delivery_partner_2, delivery_partner_an_hour_ago])
      end

      it "raises not found on show" do
        expect { query.delivery_partner(id: delivery_partner_1.id) }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context "when sorting" do
      context "when sort is +created_at" do
        let(:sort) { "+created_at" }

        it "orders by created_at in ascending order" do
          expect(query.delivery_partners).to eq([delivery_partner_an_hour_ago, delivery_partner_1, delivery_partner_2])
        end
      end

      context "when sort is -created_at" do
        let(:sort) { "-created_at" }

        it "orders by created_at in descending order" do
          expect(query.delivery_partners).to eq([delivery_partner_2, delivery_partner_1, delivery_partner_an_hour_ago])
        end
      end
    end

    context "when filtering by lead_provider" do
      subject(:query) { described_class.new lead_provider: lead_provider_2 }

      it "returns delivery partners for the specified lead_provider" do
        expect(query.delivery_partners).to eq([delivery_partner_other_lead_provider])
      end
    end

    context "when filtering by cohort" do
      subject(:query) { described_class.new lead_provider: lead_provider_1, cohort_start_years: cohort_22.start_year }

      it "returns delivery partners for the specified cohort" do
        expect(query.delivery_partners).to eq([delivery_partner_2])
      end
    end

    context "when in use in multiple cohorts in a single year" do
      subject :query do
        described_class.new(lead_provider: lead_provider_1,
                            cohort_start_years: cohort_21.start_year)
      end

      before do
        course_cohort = create(:course_cohort, registration_period: cohort_21_2, lead_provider: lead_provider_1)
        create(:delivery_partnership, delivery_partner: delivery_partner_1,
                                      course: course_cohort.course,
                                      lead_provider: lead_provider_1)
      end

      it "returns delivery partners for the specified cohort year" do
        expect(query.delivery_partners)
          .to contain_exactly(delivery_partner_1, delivery_partner_2)
      end
    end

    context "when filtering by multiple cohort start years" do
      subject(:query) do
        described_class.new(
          lead_provider: lead_provider_1,
          cohort_start_years: "#{cohort_21.start_year},#{cohort_23.start_year}",
        )
      end

      it "returns delivery partners matching any of the specified years" do
        expect(query.delivery_partners).to contain_exactly(delivery_partner_1, delivery_partner_2, delivery_partner_an_hour_ago)
      end
    end

    context "when the lead provider has no course cohort provider for the partnership's course" do
      let!(:delivery_partner_without_contract) do
        create :delivery_partner, name: "b", lead_providers: { uncontracted_course_cohort => lead_provider_1 }
      end
      let(:uncontracted_course_cohort) { create(:course_cohort, registration_period: cohort_21, course: create(:course), lead_provider: lead_provider_2) }

      it "still returns the partner" do
        expect(query.delivery_partners).to include(delivery_partner_without_contract)
      end

      context "when filtering by the cohort of that course" do
        subject(:query) { described_class.new(lead_provider: lead_provider_1, cohort_start_years: cohort_21.start_year) }

        it "does not return the partner" do
          expect(query.delivery_partners).not_to include(delivery_partner_without_contract)
        end
      end

      context "when filtering by the course identifier of that course" do
        subject(:query) { described_class.new(lead_provider: lead_provider_1, course_identifier: uncontracted_course_cohort.course.identifier) }

        it "returns the partner" do
          expect(query.delivery_partners).to contain_exactly(delivery_partner_without_contract)
        end
      end
    end

    context "when filtering by course identifier" do
      subject(:query) { described_class.new(lead_provider: lead_provider_1, course_identifier:) }

      context "with a single course identifier" do
        let(:course_identifier) { course_cohort_21.course.identifier }

        it "returns only partners the lead provider has on that course" do
          expect(query.delivery_partners).to contain_exactly(delivery_partner_1, delivery_partner_2)
        end
      end

      context "with several comma-separated course identifiers" do
        let(:course_identifier) { "#{course_cohort_21.course.identifier},#{course_cohort_23.course.identifier}" }

        it "returns partners matching any of the courses, each once" do
          expect(query.delivery_partners).to contain_exactly(delivery_partner_1, delivery_partner_2, delivery_partner_an_hour_ago)
        end
      end

      context "with an identifier that matches no course" do
        let(:course_identifier) { "unknown-course-identifier" }

        it "returns no partners" do
          expect(query.delivery_partners).to be_empty
        end
      end

      context "when combined with a cohort filter" do
        subject(:query) do
          described_class.new(
            lead_provider: lead_provider_1,
            cohort_start_years: cohort_22.start_year,
            course_identifier:,
          )
        end

        context "when the course has a matching cohort" do
          let(:course_identifier) { course_cohort_22.course.identifier }

          it "returns partners matching both filters" do
            expect(query.delivery_partners).to contain_exactly(delivery_partner_2)
          end
        end

        context "when the course has no matching cohort" do
          let(:course_identifier) { course_cohort_21.course.identifier }

          it "returns no partners" do
            expect(query.delivery_partners).to be_empty
          end
        end
      end
    end
  end

  describe "#delivery_partner" do
    let!(:delivery_partner) do
      create(:delivery_partner,
             lead_providers: {
               course_cohort_21 => lead_provider_1,
               course_cohort_22 => lead_provider_1,
               course_cohort_23 => lead_provider_2,
             })
    end

    it "raises an error if no `id` or `ecf_id` is provided" do
      expect { query.delivery_partner }.to raise_error(ArgumentError).with_message("id or ecf_id needed")
    end

    it "returns the delivery_partner using the `id`" do
      expect(query.delivery_partner(id: delivery_partner.id)).to eq(delivery_partner)
    end

    it "returns the delivery_partner using the `ecf_id`" do
      expect(query.delivery_partner(ecf_id: delivery_partner.ecf_id)).to eq(delivery_partner)
    end

    it "raises an error if the delivery_partner does not exist" do
      expect { query.delivery_partner(id: "XXX123") }.to raise_error(ActiveRecord::RecordNotFound)
    end

    context "when a `lead_provider` is specified" do
      let!(:other_delivery_partner) { create(:delivery_partner, lead_providers: { course_cohort_23 => lead_provider_2 }) }

      subject(:query) { described_class.new(lead_provider: lead_provider_1) }

      it "returns the delivery_partner if the lead_provider is in the filtered query" do
        expect(query.delivery_partner(id: delivery_partner.id)).to eq(delivery_partner)
      end

      it "raises an error if the delivery_partner is not in the filtered query" do
        expect { query.delivery_partner(ecf_id: other_delivery_partner.ecf_id) }.to raise_error(ActiveRecord::RecordNotFound)
        expect { query.delivery_partner(id: other_delivery_partner.id) }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end
end
