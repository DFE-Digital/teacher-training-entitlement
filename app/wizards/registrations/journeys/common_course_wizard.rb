module Registrations
  module Journeys
    class CommonCourseWizard < BaseJourneyWizard
      def steps_processor
        @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
          graph.add_node :check_course, Steps::Shared::Plain

          add_shared_wizard(
            Shared::CommonFundingEligibilityJourneyWizard.new(
              graph:,
              after: :check_course,
              before: :check_answers,
            ),
          )

          graph.add_node :check_answers, Steps::Shared::CheckAnswers
          graph.add_node :register_guidance, Steps::Shared::HtmlPartial
          graph.add_node :continue_to_register, Steps::Shared::Plain

          graph.add_edge from: :check_answers, to: :register_guidance
          graph.add_edge from: :register_guidance, to: :continue_to_register

          graph.conditional_root(potential_root: %i[check_course]) do |state|
            state["self_funded"] == "true" ? :check_answers : :check_course
          end
        end
      end

      configure_step :check_course,
                     title: lambda { |wizard|
                       I18n.t(
                         "registrations.journeys.send_inclusive_practice.steps.check_course.title",
                         course_name: wizard.course.name,
                       )
                     },
                     requires_authentication: false,
                     back_link_url: "/registrations/course-selection/courses",
                     texts: [{
                       text: [I18n.t(
                         "registrations.journeys.send_inclusive_practice.steps.check_course.text",
                         courses_url: "/registrations/course-selection/courses",
                       )],
                       text_class: "govuk-hint",
                     }]

      configure_step :check_answers,
                     title: I18n.t("registrations.journeys.send_inclusive_practice.steps.check_answers.title"),
                     requires_authentication: false,
                     back_link_url: lambda { |wizard|
                       "/registrations/course-selection/courses" if wizard.state_store["self_funded"] == "true"
                     }

      configure_step :register_guidance,
                     requires_authentication: false,
                     partial_path: "/registrations/send_inclusive_practice/register_guidance"

      configure_step :continue_to_register,
                     title: I18n.t("registrations.journeys.send_inclusive_practice.steps.continue_to_register.title"),
                     texts: (%w[eligibility_complete ready_to_register].map do |key|
                       {
                         text: [I18n.t("registrations.journeys.send_inclusive_practice.steps.continue_to_register.texts.#{key}")],
                         text_class: "govuk-body",
                       }
                     end)

    protected

      def state_keys_to_preserve_on_entry
        [:self_funded]
      end
    end
  end
end
