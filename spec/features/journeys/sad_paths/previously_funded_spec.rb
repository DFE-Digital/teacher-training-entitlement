require "rails_helper"

RSpec.feature "Previously funded participant", type: :feature do
  include Helpers::JourneyAssertionHelper
  include ApplicationHelper

  let(:teacher) { create(:teacher, :with_one_login_id) }
  let(:school) { create(:school, :with_address) }
  let(:course_cohort) { create(:course_cohort, course: Course.reception) }
  let(:lead_provider) { course_cohort.course_cohort_providers.first.lead_provider }

  before do
    previous_cohort = create(:cohort, registration_starts_at: 1.year.ago, registration_ends_at: 6.months.ago)
    previous_course_cohort = create(:course_cohort, course: course_cohort.course, cohort: previous_cohort)

    create(:application,
           :completed,
           :eligible_for_funding,
           teacher:,
           school:,
           course_cohort: previous_course_cohort,
           lead_provider: previous_course_cohort.course_cohort_providers.first.lead_provider,
           funded_place: true)

    page.set_rack_session(
      "teacher_id" => teacher.id,
      "registrations" => {
        "course_cohort_ecf_id" => course_cohort.ecf_id,
        "lead_provider_id" => lead_provider.id,
        "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
        "work_setting" => Institution::STATE_FUNDED_INSTITUTION,
        "institution_id" => school.institution.id.to_s,
        "funding_eligibility_result" => Registrations::FundingEligibilityConstants::PREVIOUSLY_FUNDED,
      },
    )
  end

  scenario "displays funding page with previously funded message (AC1)" do
    visit "/registrations/reception/ineligible-for-funding"

    expect(page).to have_text("Funding eligibility result")
    expect(page).to have_text("You've already been allocated scholarship funding")
  end

  scenario "continue button navigates to funding your course page (AC2)" do
    visit "/registrations/reception/ineligible-for-funding"

    click_button "Continue"

    expect(page).to have_current_path("/registrations/reception/funding-your-course")
    expect(page).to have_text("How are you funding your course?")
  end
end
