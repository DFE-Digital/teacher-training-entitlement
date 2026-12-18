module Admin
  module Finance
    module Statements
      module Loadable
        extend ActiveSupport::Concern

        included do
          before_action :set_statement
        end

      private

        def set_statement
          @statement = ::Statement
                         .includes(
                           :declarations,
                           :milestones,
                           course_cohorts: %i[course milestones],
                         )
                         .find(params[:id])
        end
      end
    end
  end
end
