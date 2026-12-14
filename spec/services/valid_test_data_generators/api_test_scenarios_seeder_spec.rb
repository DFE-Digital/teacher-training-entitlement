# frozen_string_literal: true

require "rails_helper"

RSpec.describe ValidTestDataGenerators::APITestScenariosSeeder do
  let(:seeder) { described_class.new(lead_provider:, academic_year:) }
  let(:lead_provider) { create(:lead_provider) }
  let(:academic_year) { 2026 }

  before do
    create_list(:institution, 2, :for_school)
    create_list(:institution, 2, :for_private_childcare_provider)
    create_list(:institution, 2, :for_local_authority)
    create(:school, :ineligible).institution.update!(subdivision_code: Institution::WALES_SUBDIVISION_CODE)
    allow(Rails).to receive(:env).and_return(environment.inquiry)
  end

  def test_emails
    seeder.send(:test_emails)
  end

  def registration_periods
    seeder.send(:registration_periods).take(4)
  end

  def registration_start_dates
    registration_periods.map(&:first)
  end

  describe "#institutions_eligible" do
    let(:course) { Course.find_by!(identifier: "tte-early-years") }
    let(:environment) { "sandbox" }

    it "raises when the only eligible institution is configured for uplift" do
      institution = Institution.open_school_or_non_school.order(:id).first!
      course.course_uplift_institutions.create!(institution:)
      allow(Institution).to receive(:open_school_or_non_school).and_return(Institution.where(id: institution.id))

      expect { seeder.send(:institutions_eligible) }
        .to raise_error(ArgumentError, "API test scenarios require an eligible institution that is not configured for uplift")
    end

    it "excludes all existing uplift institutions from the eligible pool" do
      institutions = Institution.open_school_or_non_school.order(:id).limit(2).to_a
      institutions.each { |institution| course.course_uplift_institutions.create!(institution:) }
      allow(Institution).to receive(:open_school_or_non_school).and_return(Institution.where(id: institutions.map(&:id)))

      expect { seeder.send(:institutions_eligible) }
        .to raise_error(ArgumentError, "API test scenarios require an eligible institution that is not configured for uplift")
    end
  end

  describe "#custom_data" do
    subject(:custom_data) { seeder.custom_data(nb_cohort: 1, nb_app_per_state: 2) }

    let(:environment) { "sandbox" }

    context "when creating historical data" do
      before { custom_data }

      let(:academic_year) { Time.zone.now.year - 1 }
      let(:applications) { lead_provider.applications.group_by(&:status) }
      let(:reassigned_applications) do
        ApplicationLeadProvider
          .includes(:application)
          .where(current: false)
          .map(&:application)
      end

      it "creates application each application statuses" do
        Application::STATUSES.each do |status|
          count = status == Application::PENDING ? 8 : 2
          expect(applications[status.to_s].size).to eq(count)
          expect(applications[status.to_s].map(&:eligible_for_funding)).to include(true, false)
        end
        reassigned_applications.each do |application|
          expect(application.status).to eq(Application::PENDING)
        end
        expect(reassigned_applications.size).to eq(2)
        expect(applications.keys).to match_array(Application::STATUSES)

        statements = Statement.where(lead_provider: lead_provider)
        expect(statements.pluck(:state)).to match_array(%w[paid open])
      end

      it "only assigns delivery partners to declarations for applications in England" do
        declarations = Declaration.joins(:application).where(applications: { id: lead_provider.applications.select(:id) })

        declarations.each do |declaration|
          if declaration.application.institution.in_england?
            expect(declaration.delivery_partner).to be_present

            valid_partner_ids = declaration.lead_provider
              .delivery_partners_for_course_cohort(course_cohort: declaration.course_cohort)
              .map(&:id)
            expect(valid_partner_ids).to include(declaration.delivery_partner_id)
          else
            expect(declaration.delivery_partner).to be_nil
          end
        end
      end
    end

    context "when creating historical data with 3 applications per state" do
      before { seeder.custom_data(nb_cohort: 1, nb_app_per_state: 3) }

      let(:academic_year) { Time.zone.now.year - 1 }

      it "creates declarations with uplift for a deterministically selected institution" do
        course = Course.find_by!(identifier: "tte-early-years")
        uplift_institution = course.uplift_institutions.first!
        generic_contract = ContractYear.find_by!(lead_provider:, course:, academic_year: nil)
        uplift_applications = lead_provider.applications.where(uplift_eligible: true)
        uplift_declarations = Declaration.where(application: uplift_applications)

        expect(generic_contract.uplift_percentage).to eq(BigDecimal("0.1"))
        expect(uplift_applications).to be_present
        expect(uplift_applications.map(&:institution_id).uniq).to contain_exactly(uplift_institution.id)
        expect(uplift_declarations).to be_present
        expect(uplift_declarations.map(&:uplift_value)).to all(be_positive)
      end

      it "covers all three withdrawal paths" do
        sequences = lead_provider.applications.where(status: Application::WITHDRAWN).map do |application|
          application.state_changes.order(:created_at, :id).pluck(:event)
        end

        expect(sequences).to contain_exactly(
          %w[accepted started deferred withdrawn],
          %w[accepted started withdrawn],
          %w[accepted withdrawn],
        )
      end

      it "creates passed and failed outcomes" do
        completed_declarations = Declaration.completed.where(application: lead_provider.applications)
        outcomes = Outcome.where(declaration: completed_declarations)

        expect(outcomes.pluck(:state)).to contain_exactly("passed", "failed", "passed")
      end
    end

    context "when creating present/future data" do
      before { custom_data }

      let(:academic_year) { Time.zone.now.year }
      let(:applications) { lead_provider.applications.group_by(&:status) }
      let(:reassigned_applications) do
        ApplicationLeadProvider
          .includes(:application)
          .where(current: false)
          .map(&:application)
      end

      it "creates application with status pending, accepted and rejected only" do
        [Application::PENDING, Application::ACCEPTED, Application::REJECTED].each do |status|
          count = status == "pending" ? 8 : 2
          expect(applications[status.to_s].size).to eq(count)
          expect(applications[status.to_s].map(&:eligible_for_funding)).to include(true, false)
        end
        reassigned_applications.each do |application|
          expect(application.status).to eq(Application::PENDING)
        end
        expect(reassigned_applications.size).to eq(2)
        expect(applications.keys).to contain_exactly(Application::PENDING, Application::ACCEPTED, Application::REJECTED)
      end
    end
  end

  describe "#call" do
    %w[production test].each do |env|
      context "when running in #{env} environment" do
        subject(:outcome) { seeder.call }

        let(:environment) { env }

        it { expect(outcome.success).to be false }
        it { expect(outcome.error).to eq("Only available in development, review, and sandbox environments") }

        it "does not create any data" do
          expect { seeder.call }.not_to change(Application, :count)
        end
      end
    end

    context "when running in sandbox environment" do
      subject(:outcome) { seeder.call }

      let(:environment) { "sandbox" }

      describe "successful seeding" do
        it "returns success outcome" do
          expect(outcome.error).to be_nil
          expect(outcome.success).to be true
          expect(outcome.applications_count).to eq(13)
          expect(outcome.academic_year).to eq(academic_year)
        end

        it "creates 12 applications" do
          expect { outcome }.to change(Application, :count).by(13)
        end

        it "creates 12 teachers" do
          expect { outcome }.to change(Teacher, :count).by(13)
        end

        it "creates applications with correct emails" do
          seeder.call

          created_emails = lead_provider.applications.joins(:teacher).pluck("teachers.email")

          expect(created_emails).to match_array(test_emails)
        end

        it "creates all applications in pending status" do
          seeder.call

          applications = lead_provider.updateable_applications
          expect(applications.pluck(:status).uniq).to eq([Application::PENDING])
        end

        it "creates applications with correct funding eligibility" do
          seeder.call

          eligible_count = lead_provider.updateable_applications.joins(:teacher)
                                      .where(funding_eligibility: :funded)
                                      .count

          not_eligible_count = lead_provider.updateable_applications.joins(:teacher)
                                          .where.not(funding_eligibility: :funded)
                                          .count

          expect(eligible_count).to eq(11) # All except APP-004
          expect(not_eligible_count).to eq(1) # Only APP-004
        end

        it "creates 2 cohorts" do
          expect { seeder.call }.to change(Cohort, :count).by_at_least(2)

          expect(Cohort.find_by(registration_starts_at: registration_start_dates[0])).to be_present
          expect(Cohort.find_by(registration_starts_at: registration_start_dates[2])).to be_present
        end

        it "creates 2 course_cohorts" do
          seeder.call

          course = Course.find_by!(identifier: "tte-early-years")
          primary_cohort = Cohort.find_by(registration_starts_at: registration_start_dates[0])
          secondary_cohort = Cohort.find_by(registration_starts_at: registration_start_dates[2])

          expect(CourseCohort.find_by(course:, cohort: primary_cohort)).to be_present
          expect(CourseCohort.find_by(course:, cohort: secondary_cohort)).to be_present
        end

        it "creates started and completed milestones on the course cohorts" do
          seeder.call

          course = Course.find_by!(identifier: "tte-early-years")
          course_cohorts = CourseCohort.joins(:cohort).where(course:, cohorts: { registration_starts_at: registration_start_dates })

          expect(course_cohorts.map { |course_cohort| course_cohort.milestones.pluck(:declaration_type) })
            .to all(match_array(%w[started completed]))
        end

        it "creates course-level delivery partnerships for the lead provider" do
          seeder.call

          course = Course.find_by!(identifier: "tte-early-years")
          partnerships = DeliveryPartnership.where(lead_provider:, course:)

          expect(partnerships.count).to eq(5)
          expect(partnerships.map(&:delivery_partner)).to all(be_present)
        end

        it "creates 11 applications in primary course_cohort and 1 in secondary course_cohort" do
          seeder.call

          course = Course.find_by!(identifier: "tte-early-years")
          primary_cohort = Cohort.find_by!(registration_starts_at: registration_start_dates[0])
          secondary_cohort = Cohort.find_by!(registration_starts_at: registration_start_dates[2])
          primary_course_cohort = CourseCohort.find_by!(course:, cohort: primary_cohort)
          secondary_course_cohort = CourseCohort.find_by!(course:, cohort: secondary_cohort)

          expect(lead_provider.updateable_applications.where(course_cohort: primary_course_cohort).count).to eq(11)
          expect(lead_provider.updateable_applications.where(course_cohort: secondary_course_cohort).count).to eq(1)
        end

        it "creates started and completed milestones for both course cohorts" do
          seeder.call

          course = Course.find_by!(identifier: "tte-early-years")
          course_cohorts = CourseCohort.joins(:cohort).where(course:, cohorts: { registration_starts_at: registration_start_dates })

          expect(course_cohorts).to all(
            have_attributes(
              milestones: contain_exactly(
                have_attributes(declaration_type: Milestone::STARTED),
                have_attributes(declaration_type: Milestone::COMPLETED),
              ),
            ),
          )
        end

        it "creates teachers with TRNs" do
          seeder.call

          teachers = Teacher.where(email: test_emails)
          expect(teachers.pluck(:trn_lookup_status).uniq).to eq(%w[Found])
        end

        it "creates applications with correct lead provider" do
          seeder.call

          applications = lead_provider.updateable_applications
          expect(applications.count).to eq(12)
          expect(applications.pluck(:lead_provider_id).uniq).to eq([lead_provider.id])
        end
      end

      describe "idempotency (running twice)" do
        before do
          seeder.call
        end

        it "deletes and recreates applications" do
          expect { seeder.call }.not_to change(Application, :count)
        end

        it "deletes and recreates teachers with no other applications" do
          expect { seeder.call }.not_to change(Teacher, :count)
        end

        it "does not duplicate delivery partnerships" do
          expect { seeder.call }.not_to change(DeliveryPartnership, :count)
        end

        it "does not change contract year recruitment targets" do
          targets = ContractYear.where(lead_provider:).order(:academic_year).pluck(:recruitment_target)
          expect(targets).to all(be_positive)

          seeder.call

          expect(ContractYear.where(lead_provider:).order(:academic_year).pluck(:recruitment_target)).to eq(targets)
        end

        it "keeps statements shared with other applications" do
          test_application = lead_provider.updateable_applications.first
          other_application = create(:application, lead_provider:)
          statement = create(:statement, lead_provider:)
          [test_application, other_application].each do |application|
            Declaration.new(
              application:,
              statement:,
              lead_provider:,
              declaration_type: :started,
              declaration_date: Date.current,
              state: :eligible,
            ).save!(validate: false)
          end

          seeder.call

          expect(Statement.exists?(statement.id)).to be(true)
          expect(statement.declarations.reload.map(&:application)).to contain_exactly(other_application)
        end

        it "deletes statements left without declarations" do
          test_application = lead_provider.updateable_applications.first
          statement = create(:statement, lead_provider:)
          Declaration.new(
            application: test_application,
            statement:,
            lead_provider:,
            declaration_type: :started,
            declaration_date: Date.current,
            state: :eligible,
          ).save!(validate: false)

          expect { seeder.call }.to change { Statement.exists?(statement.id) }.to(false)
        end

        it "maintains the same test emails" do
          original_emails = lead_provider.updateable_applications.joins(:teacher).pluck("teachers.email")

          seeder.call

          new_emails = lead_provider.updateable_applications.joins(:teacher).pluck("teachers.email")
          expect(new_emails).to match_array(original_emails)
        end

        it "resets all applications to pending status" do
          lead_provider.updateable_applications.limit(3).update_all(
            status: Application::ACCEPTED,
          )

          seeder.call

          expect(lead_provider.updateable_applications.pluck(:status).uniq).to eq([Application::PENDING])
        end

        it "does not delete teachers with other applications" do
          # Create another application for one of the test teachers
          teacher = Teacher.find_by(email: test_emails.first)
          other_provider = create(:lead_provider)
          create(:application, teacher: teacher, lead_provider: other_provider)

          expect { seeder.call }.to not_change(Teacher, :count)
          expect(teacher.reload).to be_present
        end
      end

      describe "with different academic year" do
        let(:academic_year) { 2027 }

        it "creates cohorts for the specified year" do
          seeder.call

          expect(Cohort.find_by(registration_starts_at: registration_start_dates[0])).to be_present
          expect(Cohort.find_by(registration_starts_at: registration_start_dates[2])).to be_present
        end
      end
    end
  end
end
