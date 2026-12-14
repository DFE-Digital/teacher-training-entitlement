require "rails_helper"

RSpec.feature "Administering feature flags", type: :feature do
  include Helpers::AdminLogin
  include_context "Stub Teacher Auth Responses"

  let(:super_admin) { create(:super_admin) }

  scenario "super admins can see the list of feature flags and change their state" do
    create(:cohort, :current)
    sign_in_as_super_admin
    visit admin_settings_features_path
    expect(page).to have_current_path(admin_settings_features_path)

    within("tr", text: "Registration open") do
      page.click_link("View")
    end
    expect(page).to have_current_path(admin_settings_feature_path("Registration open"))
    expect(page).to have_content("Registration open")
    expect(Flipper.enabled?(Feature::REGISTRATION_OPEN)).to be(true)

    fill_in "Confirm the feature flag name to change the state", with: "wrong answer"
    page.click_button "Change state"
    expect(page).to have_content("There was an error updating the feature flag.")

    fill_in "Confirm the feature flag name to change the state", with: "Registration open"
    page.click_button "Change state"
    expect(page).to have_content("You have turned the Registration open feature flag off.")
    expect(Flipper.enabled?(Feature::REGISTRATION_OPEN)).to be(false)
  end

  scenario "super admins can enable the new reception registration journey" do
    Flipper.disable(Feature::NEW_RECEPTION_REGISTRATION_JOURNEY)
    sign_in_as_super_admin
    visit admin_settings_features_path

    within("tr", text: Feature::NEW_RECEPTION_REGISTRATION_JOURNEY) do
      page.click_link("View")
    end

    fill_in "Confirm the feature flag name to change the state", with: Feature::NEW_RECEPTION_REGISTRATION_JOURNEY
    page.click_button "Change state"

    expect(page).to have_content("You have turned the #{Feature::NEW_RECEPTION_REGISTRATION_JOURNEY} feature flag on.")
    expect(Flipper.enabled?(Feature::NEW_RECEPTION_REGISTRATION_JOURNEY)).to be(true)
  end

  scenario "check all feature flag pages are not missing translations" do
    sign_in_as_super_admin

    Feature::FEATURE_FLAG_KEYS.each do |feature_flag|
      visit admin_settings_features_path
      within("tr", text: feature_flag) do
        page.click_link("View")
      end
    end
  end
end
