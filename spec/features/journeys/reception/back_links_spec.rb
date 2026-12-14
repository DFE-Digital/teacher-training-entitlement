require "rails_helper"

RSpec.feature "Reception journey back links", :no_js, :with_default_lead_provider, type: :feature do
  include Helpers::JourneyAssertionHelper
  include Helpers::ReceptionPathHelper
  include_context "Stub Teacher Auth Responses"

  scenario "back links are available throughout the journey" do
    start_registration

    expect(page).to have_link("Back", href: "/registrations/reception/start")

    choose_current_course_start_date

    expect(page).to have_link("Back", href: "/registrations/reception/course-start-date")
  end
end
