require "rails_helper"

RSpec.describe DeliveryPartner, type: :model do
  describe "auditing", :versioning do
    before { PaperTrail.request.whodunnit = "AdminUser 42" }

    after { PaperTrail.request.whodunnit = nil }

    it { is_expected.to be_versioned }

    context "when created" do
      let!(:partner) { create(:delivery_partner) }

      it "records a create version attributed to the admin" do
        version = partner.versions.last
        expect([version.event, version.whodunnit]).to eq(["create", "AdminUser 42"])
      end
    end

    context "when renamed" do
      let(:partner) { create(:delivery_partner) }

      before { partner.update!(name: "Renamed Partner") }

      it "records the name change" do
        expect(partner.versions.last.object_changes["name"].last).to eq("Renamed Partner")
      end
    end
  end

  describe "search scopes" do
    describe ".name_similar_to" do
      subject { described_class.name_similar_to(name) }

      shared_examples "matching a delivery partner using" do |name:, existing_delivery_partner_name:|
        let(:matching_delivery_partner) { create :delivery_partner, name: existing_delivery_partner_name }
        let(:name) { name }

        before { matching_delivery_partner }

        it "matches '#{name}' to the delivery partner with name '#{existing_delivery_partner_name}'" do
          expect(subject).to include matching_delivery_partner
        end

        it "doesn't have duplicates" do
          expect(subject.uniq.count).to eq subject.count
        end
      end

      context "when a delivery partner name matches exactly" do
        let(:name) { "The Example TSH" }

        before { create :delivery_partner, name: }

        it "doesn't return anything" do
          expect(subject).to be_empty
        end
      end

      context "when a delivery partner name has typos" do
        it_behaves_like "matching a delivery partner using", name: "The Julain TSH", existing_delivery_partner_name: "The Julian TSH" # one typo
        it_behaves_like "matching a delivery partner using", name: "The Julain THS", existing_delivery_partner_name: "The Julian TSH" # two typos
      end

      context "when a delivery partner name is similar" do
        it_behaves_like "matching a delivery partner using", name: "Alban Teaching School Hub", existing_delivery_partner_name: "Alban TSH"
        it_behaves_like "matching a delivery partner using", name: "The Alban Teaching School Hub", existing_delivery_partner_name: "Alban TSH"

        it_behaves_like "matching a delivery partner using", name: "Julian Teaching School Hub", existing_delivery_partner_name: "The Julian TSH"
        it_behaves_like "matching a delivery partner using", name: "The Julian Teaching School Hub", existing_delivery_partner_name: "The Julian TSH"

        it_behaves_like "matching a delivery partner using", name: "Julian TSH", existing_delivery_partner_name: "The Julian TSH"
        it_behaves_like "matching a delivery partner using", name: "East London TSH", existing_delivery_partner_name: "East London Teaching School Hub"
        it_behaves_like "matching a delivery partner using", name: "Julian TSH", existing_delivery_partner_name: "The Julian Teaching School Hub"

        it_behaves_like "matching a delivery partner using", name: "Alliance of Leading Learning", existing_delivery_partner_name: "ALL (Alliance of Leading Learning)"
        it_behaves_like "matching a delivery partner using", name: "Sacred Heart Alliance", existing_delivery_partner_name: "The Bishop Fraser Trust/Sacred Heart Alliance"
        it_behaves_like "matching a delivery partner using", name: "The Cardinal Vaughan Memorial School", existing_delivery_partner_name: "Kent Teaching School Hub/The Cardinal Vaughan Memorial School"
      end

      context "when there are many Teaching School Hubs" do
        let(:name) { "Some Teaching School Hub" }

        before do
          create_list(:delivery_partner, 20) do |delivery_partner|
            delivery_partner.name = "The #{Faker::Company.unique.name} Teaching School Hub"
            delivery_partner.save!
          end
        end

        it "doesn't return all the Teaching School Hubs" do
          expect(subject.count).to be < 20
        end
      end

      context "when there are many Delivery Partners beginning with 'The'" do
        let(:name) { "The Example School" }

        before do
          create_list(:delivery_partner, 20) do |delivery_partner|
            delivery_partner.name = "The #{Faker::Company.unique.name} School"
            delivery_partner.save!
          end
        end

        it "doesn't return all the Delivery Patners beginning with 'The'" do
          expect(subject.count).to be < 20
        end
      end
    end
  end

  describe "attributes" do
    subject { described_class.create(name: "new partner") }

    let(:uuid_format) { /\A[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\z/ }

    it { is_expected.to have_attributes ecf_id: uuid_format }
  end

  describe "relationships" do
    it { is_expected.to have_many(:delivery_partnerships) }
    it { is_expected.to have_many(:lead_providers).through(:active_delivery_partnerships) }
    it { is_expected.to have_many(:courses).through(:active_delivery_partnerships) }
    it { is_expected.to have_many(:course_cohorts).through(:courses) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of :name }

    describe "uniqueness" do
      before { create :delivery_partner }

      it { is_expected.to validate_uniqueness_of(:ecf_id).case_insensitive }
      it { is_expected.to validate_uniqueness_of(:name).case_insensitive }
    end
  end

  describe "#course_cohorts_for_lead_provider" do
    subject { delivery_partner.course_cohorts_for_lead_provider(lead_provider) }

    let(:delivery_partner) { create :delivery_partner, lead_providers: { course => lead_provider, other_course => other_lead_provider } }
    let(:lead_provider) { create :lead_provider }
    let(:other_lead_provider) { create :lead_provider }
    let(:course) { create(:course, lead_provider:) }
    let(:other_course) { create(:course) }
    let(:cohort) { create :cohort, registration_starts_at: Date.new(2023, 9, 1) }
    let(:other_cohort) { create :cohort, registration_starts_at: Date.new(2024, 5, 1) }

    before do
      create(:course_cohort, course:, registration_period: cohort, lead_provider:)
      create(:course_cohort, course:, registration_period: other_cohort, lead_provider:)
    end

    it "returns every course cohort of courses the partner delivers for the lead provider" do
      expect(subject).to match_array(course.course_cohorts)
    end

    it "does not return course cohorts of courses delivered for other lead providers" do
      expect(subject).not_to include(*other_course.course_cohorts)
    end

    context "when the lead provider has no course cohort provider for one of the course's cohorts" do
      let(:uncontracted_course_cohort) { CourseCohort.find_by!(course:, registration_period: other_cohort) }

      before do
        CourseCohortProvider.where(course_cohort: uncontracted_course_cohort, lead_provider:).delete_all
      end

      it "does not return that course cohort" do
        expect(subject).to match_array(course.course_cohorts - [uncontracted_course_cohort])
      end
    end
  end

  describe "archived delivery partnerships" do
    let(:delivery_partner) { create(:delivery_partner) }
    let(:lead_provider) { create(:lead_provider) }
    let(:course) { create(:course) }
    let(:other_lead_provider) { create(:lead_provider) }
    let(:other_course) { create(:course) }

    before do
      create(:delivery_partnership, delivery_partner:, lead_provider:, course:)
      create(:delivery_partnership, delivery_partner:, lead_provider: other_lead_provider, course: other_course, archived_at: 1.day.ago)
    end

    it { expect(delivery_partner.lead_providers).to contain_exactly(lead_provider) }
    it { expect(delivery_partner.courses).to contain_exactly(course) }
    it { expect(delivery_partner.delivery_partnerships.count).to eq(2) }
    it { expect(course.delivery_partners).to contain_exactly(delivery_partner) }
    it { expect(other_course.delivery_partners).to be_empty }
    it { expect(other_lead_provider.delivery_partners).to be_empty }
    it { expect(lead_provider.delivery_partners).to contain_exactly(delivery_partner) }
    it { expect(other_course.active_delivery_partnerships).to be_empty }
  end
end
