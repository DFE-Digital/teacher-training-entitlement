module Registrations
  module Journeys
    module Shared
      class CommonFundingEligibilityJourneyWizard
        include BaseJourneyWizard::StepConfiguration

        def initialize(graph:, after:, before:)
          @graph = graph
          @after = after
          @before = before
        end

        def add_to_graph
          graph.add_node :placeholder, Steps::Shared::Plain
          graph.add_edge from: :placeholder, to: before
          graph.add_edge from: after, to: :placeholder
        end

        configure_step :placeholder,
                       title: "Placeholder for funding eligibility",
                       requires_authentication: false,
                       texts: [{
                         text: ["This is a placeholder for the eligibility check"],
                         text_class: "govuk-heading-m",
                       }],
                       back_link_step: ->(wizard) { wizard.after }

        attr_reader :after

      private

        attr_reader :graph, :before
      end
    end
  end
end
