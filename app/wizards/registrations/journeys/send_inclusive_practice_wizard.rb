module Registrations
  module Journeys
    class SendInclusivePracticeWizard < BaseJourneyWizard
      def steps_processor
        @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
          graph.add_node :check_course, Steps::Shared::Plain

          add_shared_wizard(
            Shared::SendFundingEligibilityJourneyWizard.new(
              graph:,
              after: :check_course,
              before: :check_answers,
            ),
          )

          graph.add_node :check_answers, Steps::Shared::CheckAnswers

          graph.conditional_root(potential_root: %i[check_course]) do |state|
            state["self_funded"] == "true" ? :check_answers : :check_course
          end
        end
      end

      configure_step :check_course,
                     title: ->(wizard) { "You are checking funding eligibility for the #{wizard.course.name} NPD course" },
                     requires_authentication: false,
                     back_link_url: "/registrations/course-selection/courses",
                     texts: [{
                       text: ["If you want to check for a different course you can <a href=\"/registrations/course-selection/courses\">change your course</a>"],
                       text_class: "govuk-hint",
                     }]

      configure_step :check_answers,
                     title: "Check your answers",
                     requires_authentication: false,
                     redirect_path: "/applications",
                     back_link_url: lambda { |wizard|
                       "/registrations/course-selection/courses" if wizard.state_store["self_funded"] == "true"
                     }

    protected

      def state_keys_to_preserve_on_entry
        [:self_funded]
      end
    end
  end
end
