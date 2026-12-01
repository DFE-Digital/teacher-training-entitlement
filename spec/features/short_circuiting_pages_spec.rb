require "rails_helper"

RSpec.feature "Short circuiting pages", skip: "spike", type: :feature do
  include_context "Stub Teacher Auth Responses"

  scenario "visit /registration/check-answers directly" do
    visit "/registration/check-answers"
    expect(page).to have_current_path("/")
  end
end
