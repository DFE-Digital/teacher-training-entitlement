require "rails_helper"

RSpec.describe Admin::Finance::Statements::ReceivedController, type: :request do
  include Helpers::NPQSeparationAdminLogin

  let(:lead_provider) { create(:lead_provider) }
  let(:statement) { create(:statement, lead_provider:) }
  let(:course_cohort) { create(:course, lead_provider:).course_cohorts.first }
  let(:uplift_application) do
    create(:application, :accepted, :with_funded_place, uplift_eligible: true, teacher: create(:teacher, full_name: "Uplift Person"), course_cohort:, lead_provider:)
  end
  let(:non_uplift_application) do
    create(:application, :accepted, :with_funded_place, uplift_eligible: false, teacher: create(:teacher, full_name: "Standard Person"), course_cohort:, lead_provider:)
  end
  let(:self_funded_application) do
    create(:application, :accepted, :without_funded_place, teacher: create(:teacher, full_name: "Self Funded Person"), course_cohort:, lead_provider:)
  end
  let(:voided_application) do
    create(:application, :accepted, :with_funded_place, teacher: create(:teacher, full_name: "Voided Person"), course_cohort:, lead_provider:)
  end
  let(:completed_application) do
    create(:application, :accepted, :with_funded_place, teacher: create(:teacher, full_name: "Completed Person"), course_cohort:, lead_provider:)
  end

  before do
    sign_in_as_admin

    travel_to(statement.deadline_date) do
      create(:declaration, statement:, lead_provider:, application: uplift_application)
      create(:declaration, statement:, lead_provider:, application: non_uplift_application)
      create(:declaration, statement:, lead_provider:, application: self_funded_application)
      create(:declaration, :voided, statement:, lead_provider:, application: voided_application)
      create(:declaration, :completed, statement:, lead_provider:, application: completed_application)
    end
  end

  describe "#show" do
    it "shows only uplift eligible declarations when filtered to yes" do
      get received_admin_finance_statement_path(statement, uplift_eligible: "yes")

      expect(response.body).to include("Uplift Person")
      expect(response.body).not_to include("Standard Person")
    end

    it "shows only non uplift eligible declarations when filtered to no" do
      get received_admin_finance_statement_path(statement, uplift_eligible: "no")

      expect(response.body).to include("Standard Person")
      expect(response.body).not_to include("Uplift Person")
    end

    it "shows all declarations when no uplift filter is set" do
      get received_admin_finance_statement_path(statement)

      expect(response.body).to include("Uplift Person", "Standard Person")
    end

    it "filters by teacher name" do
      get received_admin_finance_statement_path(statement, q: "Uplift")

      expect(response.body).to include("Uplift Person")
      expect(response.body).not_to include("Standard Person")
    end

    it "shows only funded declarations when filtered to yes" do
      get received_admin_finance_statement_path(statement, funded: "yes")

      expect(response.body).to include("Uplift Person")
      expect(response.body).not_to include("Self Funded Person")
    end

    it "shows only self-funded declarations when filtered to no" do
      get received_admin_finance_statement_path(statement, funded: "no")

      expect(response.body).to include("Self Funded Person")
      expect(response.body).not_to include("Uplift Person")
    end

    it "filters by declaration status" do
      get received_admin_finance_statement_path(statement, status: "voided")

      expect(response.body).to include("Voided Person")
      expect(response.body).not_to include("Uplift Person")
    end

    it "filters by milestone" do
      get received_admin_finance_statement_path(statement, milestone: "completed")

      expect(response.body).to include("Completed Person")
      expect(response.body).not_to include("Uplift Person")
    end
  end
end
