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

  def row_cells(headers, row_text)
    headers.zip(find("tbody tr", text: row_text).all("td").map(&:text)).to_h
  end

  before do
    # Started payment per participant: £1000 * 40% = £400
    create(:course_cohort_provider, course_cohort:, lead_provider:, teacher_funding: 1000)
    course_cohort.course.milestones.detect(&:started_declaration_type?).update!(payment_percentage: 0.4)

    create_started_declaration(contract_value: 400, uplift_value: 40)
    create_started_declaration(contract_value: 400, uplift_value: 0)

    sign_in_as(create(:admin))
  end

  scenario "the received value includes the uplift" do
    visit(admin_finance_statement_path(statement))

    within(".govuk-summary-card", text: course_cohort.course.name) do
      within(first("table.govuk-table")) do
        headers = all("thead th").map(&:text)

        expect(row_cells(headers, "Started")).to include(
          "Participants" => "2",
          "Payment per participant" => "£400.00",
          "Uplift" => "£40.00",
          "Total" => "£840.00",
        )
        expect(row_cells(headers, "Total")).to include(
          "Uplift" => "£40.00",
          "Total" => "£840.00",
        )
      end
    end
  end
end
