module Registrations
  module Journeys
    class CourseSelectionWizard < BaseJourneyWizard
      JOURNEY_SLUG = "course-selection".freeze
      COURSES_STEP = "courses".freeze

      def steps_processor
        @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
          graph.add_node :start, Steps::Shared::HtmlPartial
          graph.add_node :courses, Steps::Shared::RadioButtons
          graph.root :start
          graph.add_edge from: :start, to: :courses
        end
      end

      configure_step :start,
                     title: I18n.t("registrations.journeys.course_selection.steps.start.title"),
                     requires_authentication: false,
                     answer_key: :self_funded,
                     partial_path: "registrations/course_selection/start"

      configure_step :courses,
                     title: I18n.t("registrations.journeys.course_selection.steps.courses.title"),
                     requires_authentication: false,
                     answer_key: :course_journey_slug,
                     answer_display_name: I18n.t("registrations.journeys.course_selection.steps.courses.answer_display_name"),
                     requires_answer: true,
                     required_answer_message: I18n.t("registrations.journeys.course_selection.steps.courses.required_answer_message"),
                     redirect_path: "/registrations/:course_journey_slug",
                     answer_groups: lambda { |_wizard|
                       [
                         {
                           heading: I18n.t("registrations.journeys.course_selection.steps.courses.answer_groups.send"),
                           answers: Course.send_course_groups.displayable.map do |course|
                             { "name" => course.name, "value" => course.identifier }
                           end,
                         },
                         {
                           heading: I18n.t("registrations.journeys.course_selection.steps.courses.answer_groups.early_years"),
                           answers: Course.reception_course_groups.displayable.map do |course|
                             { "name" => course.name, "value" => course.identifier }
                           end,
                         },
                       ]
                     }

      def journey_slug
        JOURNEY_SLUG
      end
    end
  end
end
