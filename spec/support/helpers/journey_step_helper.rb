module Helpers
  module JourneyStepHelper
    def choose_a_school(js:, name:)
      if js
        navigate_to_page(path: "/registration/choose-school", submit_form: true) do
          within ".npq-js-reveal" do
            page.fill_in "Select your workplace", with: name
          end

          page.find("#registration-wizard-institution-id-field__option--0").click
        end
      else
        navigate_to_page(path: "/registration/choose-school", submit_form: true) do
          within ".npq-js-hidden" do
            page.fill_in "Select your workplace", with: name
          end

          page.click_button("Continue")
          page.choose name
        end
      end
    end

    def choose_a_childcare_provider(js:, name:)
      if js
        navigate_to_page(path: "/registration/choose-childcare-provider", submit_form: true) do
          within ".npq-js-reveal" do
            page.fill_in "Select your workplace", with: "open"
          end

          page.find("#nursery-picker__option--0").click
        end
      else
        navigate_to_page(path: "/registration/choose-childcare-provider", submit_form: true) do
          within ".npq-js-hidden" do
            page.fill_in "Select your workplace", with: name
          end

          page.click_button("Continue")
          page.choose name
        end
      end
    end

    def choose_teacher_catchment(js:, region:)
      if js
        expect_page_to_have(path: "/registration/teacher-catchment", submit_form: true) do
          page.choose(region, visible: :all)
        end
      else
        # NOTE: we have more than one 'Falkland Islands' in the list, assuming it's there
        #       because of the autocompletion. Either way, we can't select like this because
        #       we'll get an ambiguous match:
        #
        # select(country_name, from: "Which country do you teach in?")
        #
        # instead we need to find all matches and select the first
        expect_page_to_have(path: "/registration/teacher-catchment", submit_form: true) do
          page.choose(region)
        end
      end
    end
  end
end
