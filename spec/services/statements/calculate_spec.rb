require "rails_helper"

RSpec.describe Statements::Calculate do
  include Helpers::Declarations

  subject(:calculate) { described_class.new(statement:, scope:) }

  let(:lead_provider) { create(:lead_provider) }
  let(:statement) { create(:statement, lead_provider:, start_date: Date.current.beginning_of_month, deadline_date: Date.current) }
  let(:scope) { nil }

  describe "#course_cohorts" do
    subject(:course_cohorts) { described_class.new(statement:).course_cohorts }

    let(:application) { create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:) }
    let(:milestone) { course_milestone(course_cohort.course, :started) }
    let!(:course_cohort) do
      create(:course_cohort).tap do |course_cohort|
        create(:course_cohort_provider, course_cohort:, lead_provider:, teacher_funding: 100, recruitment_target: 20)
      end
    end

    before do
      started_received(application:, statement:, milestone:)
    end

    it "returns array of CourseCohortCalculator" do
      expect(course_cohorts.first).to be_a(Statements::CourseCohortCalculator)
    end
  end

  describe "#applications_by_declaration_type" do
    include_context "with started and completed declarations"

    subject(:applications_by_declaration_type) { described_class.new(statement:, scope:).applications_by_declaration_type(filters:) }

    let(:filters) { {} }
    let(:course) { create(:course, name: "npd reception", identifier: "npd-r", lead_provider:) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:completed_milestone) { course_milestone(course_cohort.course, :completed) }
    let(:course_cohort) { course.course_cohorts.first }
    let(:paid_statement) { create(:statement, :paid, lead_provider:) }
    let(:payable_statement) { create(:statement, :payable, lead_provider:) }

    context "with expected scope" do
      let(:scope) { :expected }

      it "groups expected applications by declaration type" do
        expect(applications_by_declaration_type.keys).to contain_exactly(Milestone::STARTED, Milestone::COMPLETED)
      end
    end

    context "with outstanding scope" do
      let(:scope) { :outstanding }

      it "groups outstanding applications by declaration type" do
        expect(applications_by_declaration_type.keys).to contain_exactly(Milestone::STARTED, Milestone::COMPLETED)
      end
    end

    context "without an application scope" do
      it "raises an error" do
        expect { applications_by_declaration_type }.to raise_error(ArgumentError, "scope must be one of: expected, outstanding")
      end
    end

    describe "filters" do
      let(:teachers) do
        ["Julian Moore", "Andy Smith", "Ian Carter", "Blake Tian"].map { |full_name| create(:teacher, full_name:) }
      end
      let(:funded_apps) do
        teachers.map do |teacher|
          create(:application, :accepted, :with_funded_place, teacher:, course_cohort:, lead_provider:)
        end
      end

      context "with declaration type filter" do
        let(:scope) { :expected }
        let(:filters) { { declaration_type: Milestone::STARTED } }

        it "applications expected a completed declaration" do
          expect(applications_by_declaration_type.keys).to contain_exactly(Milestone::STARTED)
          names = applications_by_declaration_type[Milestone::STARTED].map { _1.teacher.full_name }
          expect(names).to contain_exactly("Blake Tian")
        end
      end

      context "with teacher name filter" do
        let(:scope) { :expected }
        let(:filters) { { teacher_name: "ian" } }

        it "applications to teacher to have ian in full_name" do
          names = applications_by_declaration_type.values.flatten.map { _1.teacher.full_name }
          # Blake Tian is expected both started & completed declarations
          expect(names).to contain_exactly("Julian Moore", "Ian Carter", "Blake Tian", "Blake Tian")
        end
      end

      context "with uplift eligible filter" do
        let(:uplift_application) do
          create(:application, :accepted, :with_funded_place, uplift_eligible: true, teacher: create(:teacher, full_name: "Uplift Person"), course_cohort:, lead_provider:)
        end

        let(:names) { applications_by_declaration_type.values.flatten.map { _1.teacher.full_name } }

        before { uplift_application }

        context "with expected scope filtered to yes" do
          let(:scope) { :expected }
          let(:filters) { { uplift_eligible: true } }

          it "returns only uplift eligible applications" do
            expect(names).to contain_exactly("Uplift Person")
          end
        end

        context "with expected scope filtered to no" do
          let(:scope) { :expected }
          let(:filters) { { uplift_eligible: false } }

          it "excludes uplift eligible applications" do
            expect(names).not_to include("Uplift Person")
            expect(names).not_to be_empty
          end
        end

        context "with outstanding scope filtered to yes" do
          let(:scope) { :outstanding }
          let(:filters) { { uplift_eligible: true } }

          it "returns only uplift eligible applications" do
            expect(names).to contain_exactly("Uplift Person")
          end
        end
      end
    end
  end

  describe "#summary_rows across multiple course_cohorts" do
    include_context "with started and completed declarations"

    before do
      send_course = create(:course, name: "npd send", identifier: "npd-s", lead_provider:)
      send_course_cohort = send_course.course_cohorts.first
      milestone = course_milestone(send_course, :started)
      create_list(:application, number_of_other_course_apps, :accepted, :with_funded_place, course_cohort: send_course_cohort, lead_provider:).each do |application|
        started_received(application:, statement:, milestone:)
      end
    end

    let(:number_of_other_course_apps) { 1 }
    let(:course) { create(:course, name: "npd reception", identifier: "npd-r", lead_provider:) }
    let(:started_milestone) { course.milestones.detect(&:started_declaration_type?) }
    let(:completed_milestone) { course.milestones.detect(&:completed_declaration_type?) }
    let(:course_cohort) { course.course_cohorts.first }
    let(:paid_statement) { create(:statement, :paid, lead_provider:) }
    let(:payable_statement) { create(:statement, :payable, lead_provider:) }
    let(:expected_rows) do
      [
        {
          declaration_type: Milestone::STARTED,
          expected: 1 + number_of_other_course_apps,
          received: 1 + number_of_other_course_apps,
          outstanding: 0,
        },
        {
          declaration_type: Milestone::COMPLETED,
          expected: 4 + number_of_other_course_apps,
          received: 3,
          outstanding: 1 + number_of_other_course_apps,
        },
        {
          declaration_type: "Total",
          expected: 5 + 2 * number_of_other_course_apps,
          received: 4 + number_of_other_course_apps,
          outstanding: 1 + number_of_other_course_apps,
        },
      ]
    end

    it "sum across course_cohorts for funded applications" do
      calculate.summary_rows.zip(expected_rows).each do |row, expected_row|
        expect(row).to match_statement_row(expected_row)
      end
    end
  end

  describe "#total_output_payment" do
    it "sums billable declaration values" do
      create(:declaration, :eligible, statement:, value: 100)
      create(:declaration, :eligible, statement:, value: 50)

      expect(subject.total_output_payment).to eq(150.0)
    end

    it "returns zero when no declarations" do
      expect(subject.total_output_payment).to eq(0.0)
    end
  end

  describe "#total_clawbacks" do
    it "sums clawback declaration values" do
      create(:clawback_declaration, statement:, value: -100)
      create(:clawback_declaration, statement:, value: -60)

      expect(subject.total_clawbacks).to eq(-160.0)
    end

    it "returns zero when no clawbacks" do
      expect(subject.total_clawbacks).to eq(0.0)
    end
  end

  describe "#total_adjustments" do
    it "sums adjustment amounts" do
      create(:adjustment, statement:, amount: 100)
      create(:adjustment, statement:, amount: 200)

      expect(subject.total_adjustments).to eq(300)
    end
  end

  describe "#total_voided" do
    before do
      create(:declaration, :voided, statement:)
    end

    it "counts voided declarations" do
      expect(subject.total_voided).to eq(1)
    end
  end

  describe "#total_payment" do
    it "calculates total as output + clawbacks + adjustments + reconcile" do
      create(:declaration, :eligible, statement:, value: 500)
      create(:clawback_declaration, statement:, value: -100)
      create(:adjustment, statement:, amount: 50)
      statement.update!(reconcile_amount: 25)

      expect(subject.total_payment).to eq(475.0)
    end
  end
end
