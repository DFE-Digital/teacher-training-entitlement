require "rails_helper"

# This is the exact scenario from bug CPDNPQ-2812.
# The main issue is the steps when clicking 'Back' are completely wrong.
# The fix put in was just a quick fix - making the back steps correct will also fix the issue, but it's a larger piece of work (see CPDNPQ-3053).
RSpec.feature "Sad journey", :with_default_lead_provider, type: :feature do
  include Helpers::JourneyAssertionHelper
  include Helpers::ReceptionPathHelper
  include ApplicationHelper

  include_context "Stub Teacher Auth Responses"

  context "when JavaScript is enabled", :js do
    scenario("teacher catchment not in England (with JS)") { run_scenario }
  end

  context "when JavaScript is disabled" do
    scenario("teacher catchment not in England (without JS)") { run_scenario }
  end

  def run_scenario
    start_registration
    choose_current_course_start_date
    choose_provider(LeadProvider.first)
    choose_teacher_catchment("No")

    expect_page_to_have(path: "/registrations/reception/ineligible-for-funding")
  end
end
