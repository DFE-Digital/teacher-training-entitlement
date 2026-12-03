require "rails_helper"

RSpec.feature "Direct navigation within the reception journey", type: :feature do
  include Helpers::ReceptionPathHelper

  include_context "Stub Teacher Auth Responses"

  before do
    course_cohort = reception_course_cohort
    page.set_rack_session(
      "registrations" => {
        "course_cohort_ecf_id" => course_cohort.ecf_id,
        "funding_eligibility_result" => Registrations::FundingEligibilityConstants::FUNDED,
      },
    )
  end

  reception_steps = %w[
    start
    course-start-date
    cannot-register-yet
    choose-your-provider
    teacher-catchment
    work-setting
    choose-school
    possible-funding
    ineligible-for-funding
    funding-your-course
    share-provider
    check-answers
  ]

  reception_steps.each do |step|
    scenario "Navigating directly to the #{step} page does not raise an error" do
      visit "/registrations/reception/#{step}"

      expect(page).to have_current_path("/registrations/reception/#{step}")
    end
  end
end
