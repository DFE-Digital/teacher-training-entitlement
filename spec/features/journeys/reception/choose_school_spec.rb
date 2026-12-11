require "rails_helper"

RSpec.feature "Reception journey workplace search", :no_js, :with_default_lead_provider, type: :feature do
  include Helpers::JourneyAssertionHelper
  include Helpers::ReceptionPathHelper

  include_context "Stub Teacher Auth Responses"

  scenario "searches for and selects a workplace without JavaScript" do
    school = create(:school, name: "Example Reception School", address_1: "1 Example Street", town: "London")

    start_registration
    choose_current_course_start_date
    choose_provider(LeadProvider.first)
    choose_teacher_catchment("Yes")
    choose_work_setting("State-funded nursery, pre-school, school or academy trust")

    choose_school_path = "/registrations/reception/choose-school"
    expect(page).to have_field("choose-school[step_answer]", disabled: true, visible: :all)

    expect_page_to_have(path: choose_school_path, submit_form: true) do
      fill_in "choose-school[no_js_institution_search]", with: school.name
    end

    expect(page).to have_content(school.name)
    expect(page).to have_content("1 Example Street, London")

    expect_page_to_have(path: choose_school_path, submit_form: true) do
      choose school.name
    end

    expect(page).not_to have_current_path(choose_school_path)
  end
end
