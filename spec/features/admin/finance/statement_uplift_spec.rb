require "rails_helper"

RSpec.feature "Statement with uplifted declarations", type: :feature do
  include Helpers::AdminLogin

  let(:statement) { create(:statement) }
  let(:lead_provider) { statement.lead_provider }
  let(:course_cohort) { create(:course_cohort, course: create(:course, :npd_eirt)) }

  def create_started_declaration(contract_value:, uplift_value:)
    application = create(:application, :accepted, :with_funded_place, course: course_cohort.course, course_cohort:, lead_provider:)
    create(
      :declaration,
      state: :eligible,
      application:,
      course: course_cohort.course,
      course_cohort:,
      lead_provider:,
      statement:,
      contract_value:,
      uplift_value:,
      value: contract_value + uplift_value,
    )
  end

  before do
    create(:course_cohort_provider, course_cohort:, lead_provider:, teacher_funding: 1000)
    create_started_declaration(contract_value: 400, uplift_value: 40)
    create_started_declaration(contract_value: 400, uplift_value: 0)

    sign_in_as(create(:admin))
  end

  scenario "the received value includes the uplift" do
    visit(admin_finance_statement_path(statement))

    within(".govuk-summary-card", text: course_cohort.course.name) do
      within(first("table.govuk-table")) do
        expect(find("tbody tr", text: "Started")).to have_content("£840.00")
        expect(find("tbody tr", text: "Total")).to have_content("£840.00")
      end
    end
  end
end
