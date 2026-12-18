require "rails_helper"

RSpec.feature "SEND registration journeys", :no_js, :with_default_lead_provider, type: :feature do
  include Helpers::JourneyAssertionHelper

  shared_examples "a SEND registration journey" do
    scenario "self-funded registration goes straight to check answers" do
      start_course_selection(self_funded: true)
      choose_course

      expect(page).to have_current_path("/registrations/#{course.identifier}/check-answers", ignore_query: true)
      expect(page).to have_text(course.name)
      expect(page).to have_text("Self-funding")
      expect(page).to have_text("Yes")

      continue_to_register_guidance
    end

    scenario "funding eligibility registration follows the shared steps" do
      start_course_selection(self_funded: false)
      choose_course

      expect(page).to have_current_path("/registrations/#{course.identifier}/check-course", ignore_query: true)
      expect(page).to have_text("You are checking funding eligibility for the #{course.name} NPD course")

      page.click_button("Continue")

      expect(page).to have_current_path("/registrations/#{course.identifier}/placeholder", ignore_query: true)
      expect(page).to have_text("Placeholder for funding eligibility")
      page.click_button("Continue")

      expect(page).to have_current_path("/registrations/#{course.identifier}/check-answers", ignore_query: true)
      expect(page).to have_text(course.name)
      expect(page).to have_no_text("Self-funding")

      continue_to_register_guidance
    end
  end

  shared_examples "returning to registration after OneLogin" do
    include_context "Stub Teacher Auth Responses"

    scenario "the signed-out teacher continues to registration after signing in", :signed_out do
      start_course_selection(self_funded: true)
      choose_course
      continue_to_register_guidance

      page.click_button("Continue")

      expect(page).to have_current_path("/registrations/#{course.identifier}/continue-to-register", ignore_query: true)
      expect(page).to have_text("Start your course registration")
      expect(page).to have_text("You've completed the eligibility check.")
    end
  end

  def start_course_selection(self_funded:)
    course
    visit "/registrations/course-selection/start"
    expect(page).to have_current_path("/registrations/course-selection/start")

    button_text = self_funded ? "I want to register as self-funded" : "Check eligibility"
    page.click_button(button_text)

    expect(page).to have_current_path("/registrations/course-selection/courses", ignore_query: true)
  end

  def choose_course
    find("input[type='radio'][value='#{course.identifier}']", visible: :all).set(true)
    page.click_button("Continue")
  end

  def continue_to_register_guidance
    page.click_button("Continue")

    expect(page).to have_current_path("/registrations/#{course.identifier}/register-guidance", ignore_query: true)
    expect(page).to have_text("You have completed the eligibility check and are now ready to register.")
  end

  context "when choose teachers send course" do
    let(:course) { create(:course, :npd_send_eip) }

    it_behaves_like "a SEND registration journey"
    it_behaves_like "returning to registration after OneLogin"
  end

  context "when choose lead send course" do
    let(:course) { create(:course, :npd_send_eipl) }

    it_behaves_like "a SEND registration journey"
    it_behaves_like "returning to registration after OneLogin"
  end
end
