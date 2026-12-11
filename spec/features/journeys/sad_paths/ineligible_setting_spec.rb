require "rails_helper"

RSpec.feature "Ineligible setting", :with_default_lead_provider, type: :feature do
  include ApplicationHelper

  let(:teacher) { create(:teacher, :with_one_login_id) }
  let(:lead_provider) { course_cohort.course_cohort_providers.first.lead_provider }
  let(:course_cohort) { create(:course_cohort, course: Course.reception) }

  context "when work setting is 'other'" do
    before do
      page.set_rack_session(
        "teacher_id" => teacher.id,
        "registrations" => {
          "course_cohort_ecf_id" => course_cohort.ecf_id,
          "lead_provider_id" => lead_provider.id,
          "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
          "work_setting" => "other",
          "funding_eligibility_result" => Registrations::FundingEligibilityConstants::INELIGIBLE_SETTING,
        },
      )
    end

    scenario "displays funding page then continues to funding your course" do
      visit "/registrations/reception/ineligible-for-funding"

      expect(page).to have_text("Funding eligibility result")
      expect(page).to have_text("you do not work in one of the eligible settings")

      click_button "Continue"

      expect(page).to have_current_path("/registrations/reception/funding-your-course")
      expect(page).to have_text("How are you funding your course?")
    end
  end

  context "when school has ineligible establishment type" do
    let(:school) { create(:school, :ineligible_establishment_type) }

    before do
      page.set_rack_session(
        "teacher_id" => teacher.id,
        "registrations" => {
          "course_cohort_ecf_id" => course_cohort.ecf_id,
          "lead_provider_id" => lead_provider.id,
          "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
          "work_setting" => Institution::STATE_FUNDED_INSTITUTION,
          "institution_id" => school.institution.id.to_s,
          "funding_eligibility_result" => Registrations::FundingEligibilityConstants::INELIGIBLE_SETTING,
        },
      )
    end

    scenario "displays funding page then continues to funding your course" do
      visit "/registrations/reception/ineligible-for-funding"

      expect(page).to have_text("Funding eligibility result")
      expect(page).to have_text("you do not work in one of the eligible settings")

      click_button "Continue"

      expect(page).to have_current_path("/registrations/reception/funding-your-course")
      expect(page).to have_text("How are you funding your course?")
    end
  end
end
