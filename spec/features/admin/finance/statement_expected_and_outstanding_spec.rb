require "rails_helper"

RSpec.feature "Statement expected and outstanding declarations", type: :feature do
  include Helpers::AdminLogin
  include Helpers::Declarations

  let(:lead_provider) { create(:lead_provider) }
  let(:statement) { create(:statement, lead_provider:, start_date: Date.current.beginning_of_month, deadline_date: Date.current) }
  let(:course_cohort) { create(:course, lead_provider:).course_cohorts.first }

  before do
    create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:, uplift_eligible: true, teacher: create(:teacher, full_name: "Uma Uplift"))
    create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:, uplift_eligible: false, teacher: create(:teacher, full_name: "Sam Standard"))

    # the statement needs a declaration for the course cohort to be listed
    received_application = create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:)
    started_received(application: received_application, statement:, milestone: course_cohort.started_milestone)

    sign_in_as(create(:admin))
  end

  %w[expected outstanding].each do |page|
    scenario "showing uplift eligibility on the #{page} page" do
      visit(public_send("#{page}_admin_finance_statement_path", statement))

      within("table.govuk-table") do
        headers = all("thead th").map(&:text)
        rows = all("tbody tr").map { |tr| headers.zip(tr.all("td").map(&:text)).to_h }

        expect(rows).to include(
          a_hash_including("Teacher" => "Uma Uplift", "Uplift eligible" => "Yes"),
          a_hash_including("Teacher" => "Sam Standard", "Uplift eligible" => "No"),
        )
      end
    end
  end
end
