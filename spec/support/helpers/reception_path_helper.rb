module Helpers
  module ReceptionPathHelper
    def start_registration
      seed_reception_course_cohort_in_session

      navigate_to_page(path: "/registrations/reception/course-start-date", submit_form: false)
    end

    def choose_current_course_start_date
      expect_page_to_have(path: "/registrations/reception/course-start-date", submit_form: true) do
        page.choose(reception_course_cohort.cohort.name, visible: :all)
      end
    end

    def choose_provider(lead_provider)
      expect_page_to_have(path: registration_step_path("choose-your-provider"), submit_form: true) do
        page.choose(lead_provider.name, visible: :all)
      end
    end

    def choose_teacher_catchment(answer)
      expect_page_to_have(path: registration_step_path("teacher-catchment"), submit_form: true) do
        page.choose(answer, visible: :all)
      end
    end

    def choose_a_school(name:, js: false)
      institution = Institution.where("name ILIKE ?", "%#{name}%").first!

      if js
        expect_page_to_have(path: registration_step_path("choose-school"), submit_form: true) do
          page.fill_in("choose-school-step-answer-field", with: name)
          page.find(
            "#choose-school-step-answer-field__listbox [role='option']",
            text: institution.name,
            wait: 5,
          ).click
        end
        return
      end

      expect_page_to_have(path: registration_step_path("choose-school"), submit_form: true) do
        page.fill_in("choose-school[no_js_institution_search]", with: name)
      end

      expect_page_to_have(path: registration_step_path("choose-school"), submit_form: true) do
        page.choose(institution.name, visible: :all)
      end
    end

    def choose_work_setting(label)
      expect_page_to_have(path: registration_step_path("work-setting"), submit_form: true) do
        page.choose(label, visible: :all)
      end
    end

    def continue_past_ineligible_funding
      expect_page_to_have(path: page.current_path, click_continue: true)
    end

    def choose_course_funding(label)
      expect_page_to_have(path: registration_step_path("funding-your-course"), submit_form: true) do
        page.choose(label, visible: :all)
      end
    end

    def agree_to_share_provider_information
      expect_page_to_have(path: registration_step_path("share-provider"), submit_form: true) do
        page.check("Yes, I agree to share my information", visible: :all)
      end
    end

    def submit_check_answers
      expect_page_to_have(path: registration_step_path("check-answers"), submit_form: true)

      expect_page_to_have(path: registration_step_path("registration-submitted")) do
        expect(page).to have_css(".govuk-panel__title", text: "Registration submitted")
        expect(page).to have_text("We have sent you a confirmation email.")
        expect(page).to have_link("View your registration details")
      end
    end

  private

    def registration_step_path(step_slug)
      "/registrations/reception/#{step_slug}"
    end

    def reception_course_cohort
      course = Course.reception
      course_cohort = course.course_cohorts.registerable.order(:training_starts_at).offset(1).first
      return course_cohort if course_cohort

      cohort = FactoryBot.create(
        :cohort,
        registration_starts_at: 2.months.ago.to_date.beginning_of_month,
        registration_ends_at: 2.months.from_now.to_date,
      )
      FactoryBot.create(:course_cohort, course:, cohort:, training_starts_at: 6.months.from_now.to_date)
    end

    def seed_reception_course_cohort_in_session
      course_cohort = reception_course_cohort

      page.set_rack_session(
        "registrations" => {
          "course_cohort_ecf_id" => course_cohort.ecf_id,
        },
      )
    end
  end
end
