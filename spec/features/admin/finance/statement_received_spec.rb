require "rails_helper"

RSpec.feature "Statement received declarations", type: :feature do
  include Helpers::AdminLogin

  let(:statement) { create(:statement) }
  let(:course_cohort) { create(:course_cohort, course: create(:course, :npd_eirt)) }

  before do
    application = create(:application, :accepted, course: course_cohort.course, course_cohort:, lead_provider: statement.lead_provider)
    create(
      :declaration,
      state: :eligible,
      application:,
      course: course_cohort.course,
      course_cohort:,
      lead_provider: statement.lead_provider,
      statement:,
      contract_value: 400,
      uplift_value: 40,
      value: 440,
    )

    sign_in_as(create(:admin))
  end

  scenario "showing the declaration value breakdown" do
    visit(received_admin_finance_statement_path(statement))

    headers = all("table.govuk-table thead th").map(&:text)
    expect(headers).to include("Contract value", "Uplift value", "Value")

    within("table.govuk-table tbody tr") do
      expect(page).to have_css("td", text: "£400.00")
      expect(page).to have_css("td", text: "£40.00")
      expect(page).to have_css("td", text: "£440.00")
    end
  end
end
