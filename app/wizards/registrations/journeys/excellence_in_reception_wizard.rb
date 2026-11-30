module Registrations
  module Journeys
    class ExcellenceInReceptionWizard < BaseJourneyWizard
      def steps_processor
        @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
          graph.add_node :course_start_date, Steps::Shared::RadioButtons
          graph.add_node :cannot_register_yet, Steps::Shared::HtmlPartial
          graph.add_node :choose_your_provider, Steps::Shared::RadioButtons
          graph.add_node :teacher_catchment, Steps::Shared::RadioButtons
          graph.add_node :work_setting, Steps::Shared::RadioButtons
          graph.add_node :choose_school, Steps::Shared::ChooseInstitution
          graph.add_node :possible_funding, Steps::Shared::HtmlPartial
          graph.add_node :ineligible_for_funding, Steps::Shared::HtmlPartial
          graph.add_node :funding_your_course, Steps::Shared::RadioButtons
          graph.add_node :share_provider, Steps::Shared::CheckBoxes
          graph.add_node :check_answers, Steps::Shared::CheckAnswers

          graph.root :course_start_date
          graph.add_multiple_conditional_edges(
            from: :course_start_date,
            branches: [
              { when: -> { state_store["course_cohort_ecf_id"] == "later" }, then: :cannot_register_yet, label: "Start later" },
            ],
            default: :choose_your_provider,
          )
          graph.add_edge from: :choose_your_provider, to: :teacher_catchment
          graph.add_multiple_conditional_edges(
            from: :teacher_catchment,
            branches: [
              { when: -> { state_store["teacher_catchment"] == Institution::ENGLAND_SUBDIVISION_CODE },
                then: :work_setting,
                label: "Works in England" },
            ],
            default: :ineligible_for_funding,
          )
          graph.add_multiple_conditional_edges(
            from: :work_setting,
            branches: [
              { when: -> { state_store["work_setting"] == Institution::STATE_FUNDED_INSTITUTION },
                then: :choose_school,
                label: "State-funded setting" },
            ],
            default: :ineligible_for_funding,
          )
          graph.add_multiple_conditional_edges(
            from: :choose_school,
            branches: [
              { when: -> { state_store["funding_eligibility_result"] == FundingEligibilityConstants::FUNDED },
                then: :possible_funding,
                label: "Eligible for funding" },
            ],
            default: :ineligible_for_funding,
          )
          graph.add_edge from: :possible_funding, to: :share_provider
          graph.add_edge from: :ineligible_for_funding, to: :funding_your_course
          graph.add_edge from: :funding_your_course, to: :share_provider
          graph.add_edge from: :share_provider, to: :check_answers
        end
      end

      configure_step :course_start_date,
                     title: "Course start",
                     answer_key: :course_cohort_ecf_id,
                     answer_display_name: "Course start",
                     requires_answer: true,
                     required_answer_message: "Choose your course start date",
                     clear_keys_on_change: %i[
                       lead_provider_id
                       teacher_catchment
                       work_setting
                       institution_id
                       funding_eligibility_result
                       funding
                       can_share_choices
                     ],
                     answers: lambda { |wizard|
                       wizard.course.course_cohorts.registerable
                         .includes(:cohort)
                         .order(:training_starts_at).map { |course_cohort|
                           { value: course_cohort.ecf_id, name: course_cohort.cohort.name }
                         } + [{ value: "later", name: "I want to start at a later date" }]
                     }

      configure_step :cannot_register_yet,
                     title: "You cannot register yet",
                     partial_path: "/registrations/excellence_in_reception/email_updates_signup"

      configure_step :choose_your_provider,
                     title: "Select your training provider",
                     answer_key: :lead_provider_id,
                     answer_display_name: "Provider",
                     required_answer_message: "Choose a provider",
                     answers: lambda { |_wizard|
                       LeadProvider.alphabetical.map { |provider| { "name" => provider.name, "value" => provider.id.to_s } }
                     }

      configure_step :teacher_catchment,
                     title: "Do you work in England?",
                     answer_key: :teacher_catchment,
                     answer_display_name: "Works in England?",
                     required_answer_message: "Select 'Yes' if you work in England",
                     clear_keys_on_change: %i[
                       work_setting
                       institution_id
                       funding_eligibility_result
                       funding
                       can_share_choices
                     ],
                     services: [
                       { class_name: ->(wizard) { wizard.course.funding_eligibility_service_class }, execute_point: :after_update },
                     ],
                     answers: [
                       { "name" => "Yes", "value" => Institution::ENGLAND_SUBDIVISION_CODE },
                       { "name" => "No", "value" => Institution::OTHER },
                     ]

      configure_step :work_setting,
                     title: "Tell us where you work",
                     answer_key: :work_setting,
                     required_answer_message: "Select the setting that you work in",
                     clear_keys_on_change: %i[
                       institution_id
                       funding_eligibility_result
                       funding
                       can_share_choices
                     ],
                     texts: [{
                       text: [
                         "Make sure the information you provide is correct, as your provider will check your details.",
                         "Register using your current workplace details, even if they will change soon.",
                       ],
                       text_class: "govuk-hint",
                     }],
                     services: [
                       { class_name: ->(wizard) { wizard.course.funding_eligibility_service_class }, execute_point: :after_update },
                     ],
                     answers: [
                       { "name" => "State-funded nursery, pre-school, school or academy trust", "value" => Institution::STATE_FUNDED_INSTITUTION },
                       { "name" => "Private nursery, pre-school or school", "value" => Institution::PRIVATE_INSTITUTION },
                       { "name" => "Other", "value" => Institution::OTHER },
                     ]

      configure_step :choose_school,
                     title: "Select your workplace",
                     answer_key: :institution_id,
                     answer_display_name: "Workplace",
                     required_answer_message: "Enter a workplace name",
                     clear_keys_on_change: %i[
                       funding_eligibility_result
                       funding
                       can_share_choices
                     ],
                     services: [
                       { class_name: ->(wizard) { wizard.course.funding_eligibility_service_class }, execute_point: :after_update },
                     ]

      configure_step :possible_funding,
                     title: "Funding eligibility result",
                     display_on_check_answers: false,
                     partial_path: "/registrations/excellence_in_reception/funding_eligibility_result"

      configure_step :ineligible_for_funding,
                     title: "Funding eligibility result",
                     display_on_check_answers: false,
                     partial_path: "/registrations/excellence_in_reception/funding_eligibility_result"

      configure_step :funding_your_course,
                     title: "How are you funding your course?",
                     answer_key: :funding,
                     answer_display_name: "Course funding",
                     required_answer_message: "Select an option",
                     answers: [
                       { "name" => "My workplace is covering the cost", "value" => "school" },
                       { "name" => "My trust is paying", "value" => "trust" },
                       { "name" => "I am paying", "value" => "self" },
                       { "name" => "My course is being paid for in another way", "value" => "another", "hint" => "For example, I am sharing the costs with my workplace" },
                     ]

      configure_step :share_provider,
                     title: "Sharing your NPD information",
                     answer_key: :can_share_choices,
                     requires_answer: true,
                     multiple_answers: false,
                     display_on_check_answers: false,
                     required_answer_message: "You must agree to share data with providers to continue",
                     answers: [{ "name" => "Yes, I agree to share my information", "value" => "1" }],
                     texts: [
                       {
                         text: [
                           "All the information you enter for your NPD registration will be shared with external organisations including auditors, evaluators, relevant bodies and training providers — this allows your provider to register you onto their course.",
                         ],
                         text_class: "govuk-body",
                       },
                       {
                         text: [
                           'For more information about who we share your data with read our <a href="https://www.gov.uk/government/publications/privacy-information-education-providers-workforce-including-teachers/privacy-information-education-providers-workforce-including-teachers#register-NPQ">privacy notice</a>.',
                         ],
                         text_class: "govuk-body",
                       },
                       {
                         text: [
                           "If you do not agree to share your information you will not be able to progress with your NPD course.",
                         ],
                         text_class: "govuk-body",
                       },
                     ]

      configure_step :check_answers,
                     title: "Check your answers and submit",
                     redirect_path: "/applications/:application_ecf_id",
                     services: [
                       { class_name: Registrations::ApplicationCreation, execute_point: :after_update },
                     ]
    end
  end
end
