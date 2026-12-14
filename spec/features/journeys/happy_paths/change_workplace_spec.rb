require "rails_helper"

RSpec.feature "Change workplace", type: :feature do
  include Helpers::JourneyAssertionHelper
  include Helpers::ReceptionPathHelper

  include_context "Stub Teacher Auth Responses"

  let(:teacher) { create(:teacher) }
  let(:school) { create(:school, :with_address) }

  before do
    course_cohort = reception_course_cohort
    page.set_rack_session(
      "teacher_id" => teacher.id,
      "registrations" => {
        "course_cohort_ecf_id" => course_cohort.ecf_id,
        "lead_provider_id" => course_cohort.lead_providers.first.id.to_s,
        "institution_id" => school.institution.id.to_s,
        "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
        "work_setting" => Institution::STATE_FUNDED_INSTITUTION,
      },
    )
  end

  scenario "displays previously selected school when returning to choose-school page", :js do
    visit "/registrations/reception/choose-school"

    within(".npq-js-reveal") do
      input = find("input[type='text']", visible: true)
      expect(input.value).to eq(school.name_with_address)
    end
  end
end
