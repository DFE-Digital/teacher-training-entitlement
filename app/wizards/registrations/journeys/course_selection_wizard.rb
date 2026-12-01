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
                     title: "Start",
                     requires_authentication: false,
                     answer_key: :self_funded,
                     partial_path: "registrations/course_selection/start"

      configure_step :courses,
                     title: "Select a course",
                     requires_authentication: false,
                     answer_key: :course_journey_slug,
                     answer_display_name: "Course",
                     requires_answer: true,
                     required_answer_message: "Select a course",
                     redirect_path: "/registrations/:course_journey_slug",
                     answer_groups: lambda { |_wizard|
                       [
                         {
                           heading: "SEND and inclusion",
                           answers: Course.send_course_groups.displayable.map do |course|
                             { "name" => course.name, "value" => course.identifier }
                           end,
                         },
                         {
                           heading: "Early years (up to age 5)",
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
