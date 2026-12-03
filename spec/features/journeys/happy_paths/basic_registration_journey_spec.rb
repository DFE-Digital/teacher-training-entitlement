require "rails_helper"

RSpec.feature "Happy journeys", :with_default_lead_provider, :with_default_school, type: :feature do
  include Helpers::JourneyAssertionHelper
  include Helpers::ReceptionPathHelper
  include ApplicationHelper

  include_context "Stub Teacher Auth Responses"

  let(:course_cohort) { reception_course_cohort }
  let(:lead_provider) { course_cohort.course_cohort_providers.first.lead_provider }

  context "when JavaScript is enabled", :js do
    scenario("registration journey (with JS)") { run_scenario(js: true) }
  end

  context "when JavaScript is disabled" do
    scenario("registration journey (without JS)") { run_scenario(js: false) }
  end

  def run_scenario(js:)
    start_registration
    choose_current_course_start_date
    choose_provider(lead_provider)
    choose_teacher_catchment("Yes")
    choose_work_setting("State-funded nursery, pre-school, school or academy trust")

    choose_a_school(js:, name: "open")
    continue_past_ineligible_funding
    agree_to_share_provider_information

    expect_page_to_have(path: "/registrations/reception/check-answers") do
      expected_answers = {
        "Course start" => course_cohort.cohort.name,
        "Course" => course_cohort.course.name,
        "Provider" => lead_provider.name,
        "Workplace" => "open manchester school – street 1, manchester",
        "Work setting" => "State-funded nursery, pre-school, school or academy trust",
        "Workplace in England" => "Yes",
      }
      answer_rows = page.all(".govuk-summary-list__row").to_h do |row|
        [row.find(".govuk-summary-list__key").text, row.find(".govuk-summary-list__value").text]
      end

      expect(answer_rows).to include(expected_answers)
    end

    page.click_button("Continue")
    expect(page).to have_current_path(application_path(Application.sole.ecf_id))

    User.last.tap do |expected_user|
      expect(expected_user.email).to eql("user@example.com")
      expect(expected_user.full_name).to eql("John Doe")
      expect(expected_user.trn).to eql("1234567")
      expect(expected_user.date_of_birth).to eql(user.date_of_birth)
      expect(expected_user.national_insurance_number).to be_nil
      expect(expected_user.applications.count).to be(1)

      expected_user.applications.first.tap do |application|
        expect(application.eligible_for_funding).to be_truthy
      end
    end
    if User.last.applications.count == 1
      navigate_to_page(path: "/applications/#{User.last.applications.last.ecf_id}", submit_form: false) do
        expect(page).to have_text(LeadProvider.first.name)
        expect(page).to have_text("NPD excellence in reception teaching")
      end
    else
      navigate_to_page(path: "/applications", submit_form: false) do
        expect(page).to have_text(LeadProvider.first.name)
        expect(page).to have_text("NPD excellence in reception teaching")
      end
    end

    deep_compare_application_data(
      "course_cohort_id" => course_cohort.id,
      "ecf_id" => latest_application.ecf_id,
      "funded_place" => nil,
      "funding_choice" => nil,
      "funding_eligibility" => "funded",
      "status" => "pending",
      "notes" => nil,
      "institution_id" => Institution.find_by(institution_reference_number: "100000").id,
      "training_starts_at" => latest_application.course_cohort.training_starts_at.to_s,
      "registration_data" => {
        "can_share_choices" => "1",
        "course_cohort_ecf_id" => course_cohort.ecf_id,
        "institution_id" => Institution.find_by(institution_reference_number: "100000").id.to_s,
        "lead_provider_id" => LeadProvider.first.id.to_s,
        "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
        "work_setting" => "state_funded_institution",
      },
    )
  end
end
