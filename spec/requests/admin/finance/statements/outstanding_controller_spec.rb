require "rails_helper"

RSpec.describe Admin::Finance::Statements::OutstandingController, type: :request do
  include Helpers::NPQSeparationAdminLogin
  include Helpers::Declarations
  include_context "with started and completed declarations"

  let(:lead_provider) { create(:lead_provider) }
  let(:statement) { create(:statement, lead_provider:, deadline_date: Date.current) }
  let(:course) { create(:course, lead_provider:) }
  let(:course_cohort) { course.course_cohorts.first }
  let(:started_milestone) { course_milestone(course_cohort.course, :started) }
  let(:completed_milestone) { course_milestone(course_cohort.course, :completed) }
  let(:paid_statement) { create(:statement, :paid, lead_provider:) }
  let(:payable_statement) { create(:statement, :payable, lead_provider:) }

  before { sign_in_as_admin }

  describe "#show" do
    before { get outstanding_admin_finance_statement_path(statement) }

    it { expect(response).to have_http_status(:ok) }
    it { expect(response).to have_attributes body: include('name="uplift_eligible"') }
  end

  describe "teacher name filter" do
    let(:matching_application) { funded_apps[3] }
    let!(:other_application) do
      create(:application, :accepted, :with_funded_place,
             teacher: create(:teacher, full_name: "Other Outstanding Person"),
             course_cohort:, lead_provider:)
    end

    before do
      get outstanding_admin_finance_statement_path(statement, q: matching_application.teacher.full_name)
    end

    it "shows only applications matching the teacher name" do
      expect(response.body).to include(%(href="#{admin_application_path(matching_application)}"))
      expect(response.body).not_to include(%(href="#{admin_application_path(other_application)}"))
    end
  end

  describe "uplift eligible filter" do
    let(:non_uplift_application) { funded_apps[3] }
    let(:uplift_application) do
      create(:application, :accepted, :with_funded_place,
             uplift_eligible: true,
             teacher: create(:teacher, full_name: "Outstanding Uplift Person"),
             course_cohort:, lead_provider:)
    end

    before { uplift_application }

    it "shows uplift eligible applications when filtered to yes" do
      get outstanding_admin_finance_statement_path(statement, uplift_eligible: "yes")

      expect(response.body).to include("Outstanding Uplift Person")
      expect(response.body).not_to include(%(href="#{admin_application_path(non_uplift_application)}"))
    end

    it "excludes uplift eligible applications when filtered to no" do
      get outstanding_admin_finance_statement_path(statement, uplift_eligible: "no")

      expect(response.body).not_to include("Outstanding Uplift Person")
      expect(response.body).to include(%(href="#{admin_application_path(non_uplift_application)}"))
    end
  end
end
