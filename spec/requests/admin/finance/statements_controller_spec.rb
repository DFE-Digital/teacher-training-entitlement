require "rails_helper"

RSpec.describe Admin::Finance::StatementsController, type: :request do
  include Helpers::NPQSeparationAdminLogin

  let(:cohort) { create(:cohort, registration_starts_at: Date.new(2024, 4, 1)) }
  let(:lead_provider) { create(:lead_provider) }
  let(:statement) { statements.first }
  let(:year) { 2024 }

  let!(:statements) do
    [
      create(:statement, lead_provider:, start_date: Date.new(2024, 10, 1), academic_year: year),
      create(:statement, lead_provider:, start_date: Date.new(2024, 11, 1), academic_year: year),
      create(:statement, lead_provider:, start_date: Date.new(2024, 12, 1), academic_year: year, output_fee: false),
    ]
  end

  before { sign_in_as_admin }

  describe "cohort filtering" do
    let(:cohort_a) { create(:cohort, registration_starts_at: Date.new(2024, 4, 1)) }
    let(:cohort_b) { create(:cohort, registration_starts_at: Date.new(2025, 4, 1)) }
    let(:filter_lead_provider) { create(:lead_provider) }

    let!(:statement_a) { create(:statement, lead_provider: filter_lead_provider, start_date: Date.new(2023, 10, 1)) }
    let!(:statement_b) { create(:statement, lead_provider: filter_lead_provider, start_date: Date.new(2023, 11, 1)) }

    before do
      create(:declaration, :started, statement: statement_a, course_cohort: create(:course_cohort, cohort: cohort_a))
      create(:declaration, :started, statement: statement_b, course_cohort: create(:course_cohort, cohort: cohort_b))
    end

    subject do
      get(cohort_admin_finance_statements_path(cohort_a))
      response
    end

    it { is_expected.to have_http_status(:ok) }

    it "only shows statements associated with the selected cohort" do
      subject
      expect(response.body).to match(/October 2023<\/td>/)
      expect(response.body).not_to match(/November 2023<\/td>/)
    end
  end

  describe "/admin/statements" do
    subject do
      get(academic_year_admin_finance_statements_path(year), params:)
      response
    end

    context "with no params" do
      let(:params) { nil }

      it { is_expected.to have_http_status(:ok) }

      it "defaults to showing only statements with output_fee true" do
        subject
        expect(response.body).to match(/October 2024<\/td>/)
        expect(response.body).to match(/November 2024<\/td>/)
        expect(response.body).not_to match(/December 2024<\/td>/)
      end
    end

    context "with params matching multiple statements" do
      let(:params) do
        {
          lead_provider_id: statement.lead_provider_id,
        }
      end

      it { is_expected.to have_http_status(:ok) }
    end

    context "with params matching multiple statements using output fee" do
      let(:params) do
        {
          output_fee: "true",
        }
      end

      it { is_expected.to have_attributes body: %r{October 2024</td>} }
      it { is_expected.to have_attributes body: %r{November 2024</td>} }
      it { is_expected.not_to have_attributes body: %r{December 2024</td>} }
    end

    context "with params matching no statement statement" do
      let(:params) do
        {
          lead_provider_id: statement.lead_provider_id,
          statement: "2000-01",
        }
      end

      it { is_expected.to have_http_status(:ok) }
    end
  end

  describe "/admin/statements/{id}" do
    subject do
      get admin_finance_statement_path(statement_id)
      response
    end

    context "when statement exists" do
      let(:statement_id) { statement.id }

      it { is_expected.to have_http_status(:ok) }
    end

    context "when the statement cannot be found", :exceptions_app do
      let(:statement_id) { -1 }

      it { is_expected.to have_http_status(:not_found) }
    end
  end

  describe "received page uplift eligible filter" do
    let(:course_cohort) { create(:course, lead_provider:).course_cohorts.first }
    let(:uplift_application) do
      create(:application, :accepted, :with_funded_place, uplift_eligible: true, teacher: create(:teacher, full_name: "Uplift Person"), course_cohort:, lead_provider:)
    end
    let(:non_uplift_application) do
      create(:application, :accepted, :with_funded_place, uplift_eligible: false, teacher: create(:teacher, full_name: "Standard Person"), course_cohort:, lead_provider:)
    end

    before do
      travel_to(statement.deadline_date) do
        create(:declaration, statement:, lead_provider:, application: uplift_application)
        create(:declaration, statement:, lead_provider:, application: non_uplift_application)
      end
    end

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

    it "renders the uplift filter on the expected and outstanding pages" do
      [expected_admin_finance_statement_path(statement, uplift_eligible: "yes"),
       outstanding_admin_finance_statement_path(statement, uplift_eligible: "no")].each do |path|
        get path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('name="uplift_eligible"')
      end
    end
  end
end
