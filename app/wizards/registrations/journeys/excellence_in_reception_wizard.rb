module Registrations
  module Journeys
    class ExcellenceInReceptionWizard < BaseJourneyWizard
      def initialize(session:, current_step: nil, current_step_params: {}, current_teacher: nil)
        super(session:, current_step:, current_step_params:, current_teacher:, course: Course.reception)
      end

      def journey_slug
        "reception"
      end

      def steps_processor
        @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
          graph.add_node :start, Steps::Shared::HtmlPartial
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
          graph.add_node :registration_submitted, Steps::Shared::HtmlPartial

          graph.root :start
          graph.add_edge from: :start, to: :course_start_date
          graph.add_multiple_conditional_edges(
            from: :course_start_date,
            branches: [
              { when: -> { state_store["course_cohort_ecf_id"] == "later" },
                then: :cannot_register_yet,
                label: I18n.t("registrations.journeys.excellence_in_reception.graph_labels.start_later") },
            ],
            default: :choose_your_provider,
          )
          graph.add_edge from: :choose_your_provider, to: :teacher_catchment
          graph.add_multiple_conditional_edges(
            from: :teacher_catchment,
            branches: [
              { when: -> { state_store["teacher_catchment"] == Institution::ENGLAND_SUBDIVISION_CODE },
                then: :work_setting,
                label: I18n.t("registrations.journeys.excellence_in_reception.graph_labels.works_in_england") },
            ],
            default: :ineligible_for_funding,
          )
          graph.add_multiple_conditional_edges(
            from: :work_setting,
            branches: [
              { when: -> { state_store["work_setting"] == Institution::STATE_FUNDED_INSTITUTION },
                then: :choose_school,
                label: I18n.t("registrations.journeys.excellence_in_reception.graph_labels.state_funded_setting") },
            ],
            default: :ineligible_for_funding,
          )
          graph.add_multiple_conditional_edges(
            from: :choose_school,
            branches: [
              { when: -> { state_store["funding_eligibility_result"] == FundingEligibilityConstants::FUNDED },
                then: :possible_funding,
                label: I18n.t("registrations.journeys.excellence_in_reception.graph_labels.eligible_for_funding") },
            ],
            default: :ineligible_for_funding,
          )
          graph.add_edge from: :possible_funding, to: :share_provider
          graph.add_edge from: :ineligible_for_funding, to: :funding_your_course
          graph.add_edge from: :funding_your_course, to: :share_provider
          graph.add_edge from: :share_provider, to: :check_answers
          graph.add_edge from: :check_answers, to: :registration_submitted
        end
      end

      configure_step :start,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.start.title"),
                     requires_authentication: false,
                     partial_path: "/registrations/excellence_in_reception/start"

      configure_step :course_start_date,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.course_start_date.title"),
                     answer_key: :course_cohort_ecf_id,
                     answer_display_name: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.course_start_date.answer_display_name",
                     ),
                     requires_answer: true,
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.course_start_date.required_answer_message",
                     ),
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
                         } + [{
                           value: "later",
                           name: I18n.t("registrations.journeys.excellence_in_reception.steps.course_start_date.answers.later"),
                         }]
                     },
                     texts: [{
                       text: ["When do you want to start a course?"],
                       text_class: "govuk-heading-m govuk-!-padding-top-4",
                     }]

      configure_step :cannot_register_yet,
                     partial_path: "/registrations/excellence_in_reception/cannot_register_yet"

      configure_step :choose_your_provider,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.choose_your_provider.title"),
                     answer_key: :lead_provider_id,
                     answer_display_name: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.choose_your_provider.answer_display_name",
                     ),
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.choose_your_provider.required_answer_message",
                     ),
                     answers: lambda { |wizard|
                       course_cohort = wizard.course.course_cohorts.find_by(ecf_id: wizard.state_store["course_cohort_ecf_id"])
                       enabled_providers = course_cohort&.lead_providers&.alphabetical&.to_a || []
                       disabled_providers = wizard.course.lead_providers.alphabetical.to_a - enabled_providers

                       enabled_answers = enabled_providers.map do |provider|
                         { name: provider.name, value: provider.id.to_s, hint: provider.hint }
                       end

                       disabled_answers = disabled_providers.map do |provider|
                         {
                           name: provider.name,
                           value: provider.id.to_s,
                           hint: I18n.t("registrations.journeys.excellence_in_reception.steps.choose_your_provider.disabled_provider_hint"),
                           disabled: true,
                         }
                       end

                       (enabled_answers + disabled_answers).sort_by { |answer| answer[:name] }
                     }

      configure_step :teacher_catchment,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.teacher_catchment.title"),
                     answer_key: :teacher_catchment,
                     answer_display_name: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.teacher_catchment.answer_display_name",
                     ),
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.teacher_catchment.required_answer_message",
                     ),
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
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.answers.yes"),
                         value: Institution::ENGLAND_SUBDIVISION_CODE,
                       },
                       { name: I18n.t("registrations.journeys.excellence_in_reception.answers.no"),
                         value: Institution::OTHER },
                     ]

      configure_step :work_setting,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.work_setting.title"),
                     answer_key: :work_setting,
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.work_setting.required_answer_message",
                     ),
                     clear_keys_on_change: %i[
                       institution_id
                       funding_eligibility_result
                       funding
                       can_share_choices
                     ],
                     texts: [{
                       text: [
                         I18n.t("registrations.journeys.excellence_in_reception.steps.work_setting.texts.accuracy"),
                         I18n.t("registrations.journeys.excellence_in_reception.steps.work_setting.texts.current_workplace"),
                       ],
                       text_class: "govuk-hint",
                     }],
                     services: [
                       { class_name: ->(wizard) { wizard.course.funding_eligibility_service_class }, execute_point: :after_update },
                     ],
                     answers: [
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.steps.work_setting.answers.state_funded"),
                         value: Institution::STATE_FUNDED_INSTITUTION,
                       },
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.steps.work_setting.answers.private"),
                         value: Institution::PRIVATE_INSTITUTION,
                       },
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.answers.other"),
                         value: Institution::OTHER,
                         divider: I18n.t(
                           "registrations.journeys.excellence_in_reception.steps.work_setting.answers.other_divider",
                         ),
                       },
                     ]

      configure_step :choose_school,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.choose_school.title"),
                     answer_key: :institution_id,
                     answer_display_name: I18n.t("registrations.journeys.excellence_in_reception.steps.choose_school.answer_display_name"),
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.choose_school.required_answer_message",
                     ),
                     clear_keys_on_change: %i[
                       funding_eligibility_result
                       funding
                       can_share_choices
                     ],
                     services: [
                       { class_name: ->(wizard) { wizard.course.funding_eligibility_service_class }, execute_point: :after_update },
                     ]

      configure_step :possible_funding,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_eligibility_result.title"),
                     display_on_check_answers: false,
                     partial_path: "/registrations/excellence_in_reception/funding_eligibility_result"

      configure_step :ineligible_for_funding,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_eligibility_result.title"),
                     display_on_check_answers: false,
                     partial_path: "/registrations/excellence_in_reception/funding_eligibility_result"

      configure_step :funding_your_course,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_your_course.title"),
                     answer_key: :funding,
                     answer_display_name: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.funding_your_course.answer_display_name",
                     ),
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.funding_your_course.required_answer_message",
                     ),
                     answers: [
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_your_course.answers.school"),
                         value: "school",
                       },
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_your_course.answers.trust"),
                         value: "trust",
                       },
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_your_course.answers.self"),
                         value: "self",
                       },
                       {
                         name: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_your_course.answers.another"),
                         value: "another",
                         hint: I18n.t("registrations.journeys.excellence_in_reception.steps.funding_your_course.answer_hints.another"),
                       },
                     ]

      configure_step :share_provider,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.share_provider.title"),
                     answer_key: :can_share_choices,
                     requires_answer: true,
                     clear_answer_before_show: true,
                     display_on_check_answers: false,
                     required_answer_message: I18n.t(
                       "registrations.journeys.excellence_in_reception.steps.share_provider.required_answer_message",
                     ),
                     answers: [{
                       name: I18n.t("registrations.journeys.excellence_in_reception.steps.share_provider.answers.agree"),
                       value: "1",
                     }],
                     texts: [
                       {
                         text: [
                           I18n.t("registrations.journeys.excellence_in_reception.steps.share_provider.texts.information_sharing"),
                         ],
                         text_class: "govuk-body",
                       },
                       {
                         text: [
                           I18n.t("registrations.journeys.excellence_in_reception.steps.share_provider.texts.privacy_notice"),
                         ],
                         text_class: "govuk-body",
                       },
                       {
                         text: [
                           I18n.t("registrations.journeys.excellence_in_reception.steps.share_provider.texts.agreement_required"),
                         ],
                         text_class: "govuk-body",
                       },
                     ]

      configure_step :check_answers,
                     title: I18n.t("registrations.journeys.excellence_in_reception.steps.check_answers.title"),
                     services: [
                       { class_name: Registrations::ApplicationCreation, execute_point: :after_update },
                     ]

      configure_step :registration_submitted,
                     partial_path: "/registrations/excellence_in_reception/registration_submitted"
    end
  end
end
