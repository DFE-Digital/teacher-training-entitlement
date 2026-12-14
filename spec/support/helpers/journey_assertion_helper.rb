module Helpers
  module JourneyAssertionHelper
    def navigate_to_page(path:, submit_form: false, submit_button_text: "Continue", &block)
      visit(path)

      expect_page_to_have(path:, submit_form:, submit_button_text:, &block)
    end

    def expect_page_to_have(path:, submit_form: false, click_continue: false, submit_button_text: "Continue", &block)
      expect(page).to have_current_path(path)

      @steps_visited ||= []
      @steps_visited << page.current_path unless page.current_path == "/"

      block.call if block_given?

      page.click_button(submit_button_text, visible: :visible) if submit_form
      if click_continue
        if page.has_button?("Continue", visible: :visible)
          page.click_button("Continue", visible: :visible)
        else
          page.click_link("Continue", visible: :visible)
        end
      end
    end

    def expect_check_answers_page_to_have_answers(values)
      check_answers_page = CheckAnswersPage.new

      expect(check_answers_page).to be_displayed

      summary_data = check_answers_page.summary_list.rows.map { |summary_item|
        [summary_item.key, summary_item.value]
      }.to_h

      expect(summary_data).to eql(values)
    end

    def expect_applicant_reached_end_of_journey(total_number_of_created_applications: 1)
      expect_page_to_have(path: "/registration/registration-submitted") do
        expect(page).to have_text("Registration submitted")
        expect(page).to have_text("We'll notify your training provider of your registration")
        expect(page).to have_link("View your registration details", href: application_path(latest_application.ecf_id))
      end

      expect(Teacher.count).to be(1)
      expect(Application.count).to be(total_number_of_created_applications)
    end

    def seed_course_cohort_in_registration_store
      course_cohort = CourseCohort.registerable.first
      return unless course_cohort

      page.set_rack_session(
        "registration_store" => {
          "course_cohort_ecf_id" => course_cohort.ecf_id,
        },
      )
    end

    def check_back_journey_is_correct
      starting_path = page.current_path
      until page.current_path == "/registration/course-start-date"
        page.click_link("Back")
        back_steps ||= []
        back_steps << page.current_path
      end
      expect(back_steps.reverse).to eq @steps_visited
      visit starting_path
    end
  end
end
